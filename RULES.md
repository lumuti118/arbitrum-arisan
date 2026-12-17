# Rules, status, and the February upgrade

## The rule this project is built around

Arbitrum Open House São Paulo buildathon terms, clause 3.1 (short quote):
a submission must *"Either be original work first created or existing work
that has been adjusted during the Buildathon (this shall mean more than
trivial development of the code base)"*, deployed on Arbitrum Sepolia,
Arbitrum One or a custom Orbit Chain. Event 8–28 February 2027; deadline
28 February 2027, 23:59 BRT. The HackQuest page says the same thing in plain
words: *"Bring an existing project or start from scratch."* Work that is not
original, or not modified during the buildathon, can be disqualified.

So, plainly: **building a baseline before 8 February is allowed; submitting
that baseline unchanged would not be.** This file exists so nobody has to guess
which part is which. No backdating, no manufactured commit history.

## What exists as of 17 December 2026 (baseline v0)

- `ArisanCircle.sol`: one fixed circle, bond + commit-reveal order,
  permissionless payout, default marking, bond return, no privileged functions
- 20 Foundry unit/fuzz/attack tests passing, plus a passing fork test running a
  full circle against the real Paxos test USDG on Arbitrum Sepolia
- One-page labelled simulation demo, deploy script, this documentation, video
- **Not** deployed live (0 testnet gas; see README), **not** registered,
  **not** submitted, no mainnet transaction, $0 spent

## Planned for 8–28 February 2027 — more than trivial, and not done yet

None of the following exists today. It will be built during the buildathon,
in public commits, and this list is the commitment it will be measured against:

1. **Live Arbitrum Sepolia deployment** with real test USDG, a public circle
   anyone can inspect, and the demo reading on-chain state instead of simulating.
2. **Factory + circle registry**: anyone creates a circle (size, amount, cadence,
   bond multiple) without deploying code; discovery page for open circles.
3. **Insurance pool**: a small percentage of each pot (circle-configurable) funds
   a shared buffer that covers repeated defaults beyond the bond — directly
   fixing v0's stated limit, with actuarial parameters shown, not magic.
4. **Gasless contributions**: EIP-2612 permit + relayer path so a member signs
   once instead of approve-then-pay, with the approval flow kept as fallback.
5. **Reputation that travels**: on-chain completion/default record per address
   across circles, so a group can price trust before inviting someone.
6. **Real users' language**: Portuguese and Bahasa Indonesia UI, mobile-first,
   amounts shown in BRL/IDR alongside USDG, WhatsApp-shareable circle links.
7. **Hardening**: invariant tests, slither pass, bond-multiple and late-window
   parameters, and a public test circle run with real people during the event.

That is new contracts (factory, pool, registry), a new transaction path
(permit/relayer), a live deployment, and a rebuilt localized frontend — a
substantial development of the code base, not a reskin.

## Target and constraints

Best Promising track. $0 total budget including gas, no KYC up front (any
grant/AML/KYC step belongs at payout), no purchased tokens, no mainnet funds.
