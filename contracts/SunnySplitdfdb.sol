// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {GoodBuildContext} from "./goodbuild/GoodBuildContext.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

error AlreadySetUp();
error NotForThisWallet();
error CheckTheDetails();
error NotOpenRightNow();
error AlreadyDone();
error NothingToCollect();

abstract contract StudioApp is ReentrancyGuard, GoodBuildContext {
    using SafeERC20 for IERC20;

    IERC20 public immutable gd;
    /// The person this app belongs to: their own wallet, passed in, because GoodBuild's daily contract deploys it.
    address public publisher;
    /// G$ this app holds for people. Never more than its balance.
    uint256 public held;

    event MoneyIn(address indexed from, uint256 amount);
    event MoneyOut(address indexed to, uint256 amount);

    constructor(IERC20 gd_, address publisher_) {
        gd = gd_;
        if (publisher_ != address(0)) _start(publisher_);
    }

    /// Runs only while a pointer to the master is being created: a contract has no code until its creation ends.
    function setUp(address publisher_) external {
        if (address(this).code.length != 0 || publisher_ == address(0)) revert AlreadySetUp();
        _start(publisher_);
    }

    function _start(address publisher_) private {
        publisher = publisher_;
        _begin();
    }

    function _begin() internal virtual {}

    modifier onlyPublisher() {
        if (_msgSender() != publisher) revert NotForThisWallet();
        _;
    }

    function _take(uint256 amount) internal {
        if (amount == 0) revert CheckTheDetails();
        held += amount;
        emit MoneyIn(_msgSender(), amount);
        gd.safeTransferFrom(_msgSender(), address(this), amount);
    }

    function _give(address to, uint256 amount) internal {
        if (amount == 0) return;
        held -= amount;
        emit MoneyOut(to, amount);
        gd.safeTransfer(to, amount);
    }

    function _words(string calldata text) internal pure {
        if (bytes(text).length == 0 || bytes(text).length > 96) revert CheckTheDetails();
    }

    /// Longer writing: a page, a pitch, a message.
    function _long(string calldata text) internal pure {
        if (bytes(text).length == 0 || bytes(text).length > 280) revert CheckTheDetails();
    }

    /// Which records a page holds, newest first: the place after its newest one, and how many it has.
    function _page(uint256 count, uint256 back, uint256 size) internal pure returns (uint256 top, uint256 shown) {
        top = back > count / size ? 0 : count - back * size;
        shown = _min(top, size);
    }

    function _pages(uint256 count, uint256 size) internal pure returns (uint256) { return count == 0 ? 1 : (count + size - 1) / size; }

    function _min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }
}

contract SunnySplitdfdb is StudioApp {
    constructor(IERC20 gd_, address publisher_) StudioApp(gd_, publisher_) {}

    error GiveSomeoneAPartFirst();
    error TeamIsFull();

    struct Person { address who; string name; uint256 parts; uint256 ready; uint256 total; }
    struct Payment { address from; string note; uint256 amount; uint256 at; }
    struct Look { uint256 time; uint256 totalParts; uint256 totalPaid; uint256 mine; bool joined; Person[] team; Payment[] payments; }

    uint256 public totalParts;
    uint256 public totalPaid;
    uint256 private perPart;
    Person[] private team;
    Payment[] private payments;
    mapping(address => uint256) private spot;
    mapping(address => uint256) private mark;

    function askToJoin(string calldata name) external {
        _words(name);
        if (spot[_msgSender()] != 0) revert AlreadyDone();
        if (team.length == 16) _dropOldestAsk();
        team.push(Person(_msgSender(), name, 0, 0, 0));
        spot[_msgSender()] = team.length;
        mark[_msgSender()] = perPart;
    }

    /// Asking never uses up the team: when the list is full, the oldest person with no parts and nothing earned makes room.
    /// Anyone with parts now, or who has ever earned, stays with everything they are owed.
    function _dropOldestAsk() private {
        for (uint256 i; i < team.length; ++i) {
            if (team[i].parts != 0 || team[i].total != 0) continue;
            spot[team[i].who] = 0;
            for (; i + 1 < team.length; ++i) {
                team[i] = team[i + 1];
                spot[team[i].who] = i + 1;
            }
            team.pop();
            return;
        }
        revert TeamIsFull();
    }

    function setParts(address who, uint256 parts) external onlyPublisher {
        if (spot[who] == 0 || parts > 100) revert CheckTheDetails();
        Person storage person = team[spot[who] - 1];
        _settle(person);
        totalParts = totalParts - person.parts + parts;
        person.parts = parts;
    }

    function payTeam(string calldata note, uint256 amount) external nonReentrant {
        _words(note);
        if (totalParts == 0) revert GiveSomeoneAPartFirst();
        perPart += amount * 1e18 / totalParts;
        totalPaid += amount;
        payments.push(Payment(_msgSender(), note, amount, block.timestamp));
        _take(amount);
    }

    function collect() external nonReentrant {
        if (spot[_msgSender()] == 0) revert NotForThisWallet();
        Person storage person = team[spot[_msgSender()] - 1];
        _settle(person);
        uint256 out = person.ready;
        if (out == 0) revert NothingToCollect();
        person.ready = 0;
        _give(_msgSender(), out);
    }

    function _settle(Person storage person) private {
        uint256 due = person.parts * (perPart - mark[person.who]) / 1e18;
        mark[person.who] = perPart;
        person.ready += due;
        person.total += due;
    }

    function look(address user) external view returns (Look memory v) {
        v.time = block.timestamp;
        v.totalParts = totalParts;
        v.totalPaid = totalPaid;
        v.joined = spot[user] != 0;
        v.team = team;
        for (uint256 i; i < v.team.length; ++i) {
            uint256 due = v.team[i].parts * (perPart - mark[v.team[i].who]) / 1e18;
            v.team[i].ready += due;
            v.team[i].total += due;
            if (v.team[i].who == user) v.mine = v.team[i].ready;
        }
        uint256 size = _min(payments.length, 8);
        v.payments = new Payment[](size);
        for (uint256 i; i < size; ++i) v.payments[i] = payments[payments.length - 1 - i];
    }
}
