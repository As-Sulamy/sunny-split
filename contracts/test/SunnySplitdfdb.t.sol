// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, Actor} from "@goodbuild/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

interface PaymentObserver { function onFixturePayment() external; }

contract CallbackDollar is ERC20 {
    PaymentObserver private observer;
    uint256 public callbacks;

    constructor() ERC20("Test Dollar", "TEST") {}
    function mint(address to, uint256 amount) external { _mint(to, amount); }
    function observe(PaymentObserver next) external { observer = next; }

    function _update(address from, address to, uint256 amount) internal override {
        super._update(from, to, amount);
        PaymentObserver next = observer;
        if (address(next) != address(0)) {
            delete observer;
            ++callbacks;
            next.onFixturePayment();
        }
    }
}

import {SunnySplitdfdb} from "../SunnySplitdfdb.sol";

contract SunnySplitdfdbTest is Test, PaymentObserver {
    CallbackDollar private gd;
    SunnySplitdfdb private app;
    Actor private guest;
    Actor private another;
    bool private nestedBlocked;

    function setUp() public {
        gd = new CallbackDollar();
        app = new SunnySplitdfdb(gd, address(this));
        guest = newActor();
        another = newActor();
        gd.mint(address(this), 10000 ether);
        gd.mint(address(guest), 10000 ether);
        gd.approve(address(app), 10000 ether);
        app.askToJoin("Ada");
        guest.exec(address(app), abi.encodeCall(app.askToJoin, ("Guest")));
        app.setParts(address(guest), 1);
    }

    function testExploitUnauthorizedCall() public {
        app.payTeam("Flyers", 100 ether);
        expectRevert(another, address(app), abi.encodeCall(app.collect, ()), "a stranger collects nothing");
        expectRevert(guest, address(app), abi.encodeCall(app.setParts, (address(guest), 50)), "only the lead sets parts");
        assertEq(app.held(), 100 ether, "the pay waits for its owner");
        guest.exec(address(app), abi.encodeCall(app.collect, ()));
        assertEq(gd.balanceOf(address(guest)), 10100 ether, "the teammate got the whole payment");
    }

    function testExploitReentrancy() public {
        gd.observe(this);
        app.payTeam("Flyers", 100 ether);
        assertEq(gd.callbacks(), 1, "ERC20 observer ran during payment");
        assertTrue(nestedBlocked, "the nested operation was blocked");
        assertEq(app.totalPaid(), 100 ether, "paid once");
    }

    function onFixturePayment() external {
        require(msg.sender == address(gd));
        try app.payTeam("Flyers", 100 ether) {} catch { nestedBlocked = true; }
    }

    function testOwnerIsTheWalletPassedIn() public {
        assertEq(app.publisher(), address(this), "the wallet passed in is the publisher");
    }

    
}
