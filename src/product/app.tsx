import type { Address } from "viem";
import { ChartPie } from "lucide-react";
import { SunnySplitdfdbAbi, SunnySplitdfdbAddress } from "../contracts";
import { chain, publicClient } from "../lib/chain";
import { G, P, T, day, gd, many, same, who, type Ctx, type Product, type View } from "../studio/kit";

const address = SunnySplitdfdbAddress[chain.id];
const load = (user: Address) => publicClient.readContract({ address: address!, abi: SunnySplitdfdbAbi, functionName: "look", args: [user], authorizationList: undefined });
type Data = Awaited<ReturnType<typeof load>>;
const sample: Data = { time: T, totalParts: 10n, totalPaid: G(48000), mine: G(4800), joined: true,
  team: [["Ada, design", 4], ["Bola, code", 3], ["Chidi, photos", 2], ["Dami, words", 1]].map(([name, parts], i) => ({ who: P(i + 1), name: String(name), parts: BigInt(parts), ready: G(Number(parts) * 1200), total: G(Number(parts) * 4800) })),
  payments: [{ from: P(8), note: "Logo and flyers for the dinner", amount: G(12000), at: T - 7000n }, { from: P(9), note: "Website, second half", amount: G(36000), at: T - 300000n }] };

function Pie({ d }: { d: Data }) {
  let turn = 0;
  const people = d.team.filter((p) => p.parts > 0n), total = Number(d.totalParts) || 1;
  return <svg className="pie" viewBox="0 0 320 230" width="370" role="img" aria-label={people.map((p) => p.name + " " + p.parts + " of " + total).join(", ") || "No shares yet"}>
    {!people.length && <><circle cx="160" cy="115" r="88" fill="#fff" stroke="var(--accent)" strokeWidth="3" strokeDasharray="8 7" /><text x="160" y="120" textAnchor="middle" fontSize="14" fill="var(--accent)">No shares yet</text></>}
    {people.map((p, i) => {
      const share = Number(p.parts) / total, a = turn * 2 * Math.PI - Math.PI / 2, mid = a + share * Math.PI, b = a + share * 2 * Math.PI * .9999;
      turn += share;
      const out = 6, x = 160 + Math.cos(mid) * out, y = 115 + Math.sin(mid) * out;
      return <g key={p.who}><path d={"M" + x + " " + y + "L" + (x + Math.cos(a) * 92) + " " + (y + Math.sin(a) * 92) + "A92 92 0 " + (share > .5 ? 1 : 0) + " 1 " + (x + Math.cos(b) * 92) + " " + (y + Math.sin(b) * 92) + "Z"} fill={i % 2 ? "var(--spark)" : "var(--accent)"} opacity={1 - Math.floor(i / 2) * .22} />
        <text x={x + Math.cos(mid) * 58} y={y + Math.sin(mid) * 58 + 5} textAnchor="middle" fontSize="14" fill={i % 2 ? "#17151c" : "#fff"}>{Math.round(share * 100)}%</text></g>;
    })}
  </svg>;
}

function view({ d, me, boss }: Ctx<Data>): View {
  return {
    scene: <Pie d={d} />,
    stats: [["Paid to the team", gd(d.totalPaid)], ["Ready for you", gd(d.mine)], ["People", String(d.team.length)]],
    title: d.mine > 0n ? "You’ve been paid" : boss && !d.joined ? "Start with yourself" : boss ? "Set everyone’s parts" : d.joined ? "You’re on the team" : "Pay or join the team",
    text: d.mine > 0n ? "Your share is waiting. It’s yours whenever you want it." : boss ? "Add your name, send the link to your team, then give each person parts below." : d.joined ? "Your share builds up with every payment." : "Clients can pay right here. Teammates can ask to join.",
    acts: [d.mine > 0n && { label: "Collect " + gd(d.mine), done: "Share collected", method: "collect" },
      !d.joined && { label: "Join the team", done: "You’re on the list", method: "askToJoin", fields: [{ key: "name", label: "Your name and job", kind: "text", hint: "Ada, design" }], args: (f) => [f.text("name")] },
      d.totalParts > 0n && { label: "Pay the team", done: "Team paid", method: "payTeam", fields: [{ key: "note", label: "What is it for?", kind: "text", hint: "Logo and flyers" }, { key: "amount", label: "Amount (G$)", kind: "gd", hint: "5000" }], args: (f) => [f.text("note"), f.gd("amount")], spend: (f) => f.gd("amount") }],
    list: { title: "The team", empty: "No one yet. Add your own name first.", cards: [...d.team.map((p) => ({ id: p.who, title: p.name, value: gd(p.total), note: (same(p.who, me) ? "You · " : "") + many(p.parts, "part"), bar: d.totalParts ? Number(p.parts) / Number(d.totalParts) : 0,
      acts: [boss && { label: "Set parts", done: "Parts updated", method: "setParts", say: "Past payments don’t change. This counts from the next one.", fields: [{ key: "parts", label: "Parts for " + p.name, kind: "number" as const, start: String(p.parts || 1) }], args: (f: { int: (k: string) => bigint }) => [p.who, f.int("parts")] }] })),
      ...d.payments.map((p) => ({ id: p.from + p.at, title: p.note, value: gd(p.amount), note: "Payment from " + who(p.from, me) + ", " + day(p.at) }))] },
  };
}

export const product: Product<Data> = { address, abi: SunnySplitdfdbAbi, icon: ChartPie, load, sample, view,
  layout: [["pie",["picture"]],["slip",["words","stats","next","extra"]],["ledger",["scene","list","how"]]],
  how: [
  "Teammates ask to join with their name.",
  "The team lead gives each person parts. Two parts earn twice as much as one.",
  "Every payment is split by the parts at that moment.",
  "Each person collects their own G$. Nobody can collect for them, or take it back."
] };
