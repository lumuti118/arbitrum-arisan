# Arisan — consórcio without the organizer

**Contribute → it pays itself.** A rotating savings circle in USDG on Arbitrum,
where the contract holds the money, fixes the payout order from everyone's
secret, and pays the scheduled member automatically. There is no organizer
withdraw in the code at all.

> **Status, honestly: baseline v0, built 17 December 2026, before the
> Arbitrum Open House São Paulo buildathon.** It is an existing project entering
> the buildathon, not work created during it. What exists today and the
> substantial upgrade planned for 8–28 February 2027 are listed separately in
> [RULES.md](RULES.md). The February work has **not** been done yet.
> Not deployed live yet — see "Deployment status" below. The web demo is a
> labelled local simulation of the contract rules, not live funds.

## The problem is the same in Jakarta and São Paulo

In Indonesia it is *arisan*: neighbours, coworkers or family each put in a fixed
amount every week or month, and one member takes the whole pot in turn. In
Brazil, *consórcio* is the formal, regulated cousin, and informal rotating
groups run on the same human trust. The failure modes are identical everywhere:

1. **The organizer (bandar) disappears with the pot**, or "borrows" it.
2. **The order is rigged** — the organizer's friends somehow draw early.
3. **Someone takes an early pot and stops contributing**, and the last members,
   usually the most patient ones, eat the loss.

Banks do not serve these circles. The circle itself is fine; the custody is not.

## One core action

Contribute your 100 USDG. When everyone is in — or the deadline passes —
**anyone** can call `payout()` and the scheduled member receives the pot.
Nobody approves it. Nobody can block it. Nobody can redirect it.

## How the contract works (`src/ArisanCircle.sol`)

- **Fixed circle.** 3–50 members set at deployment, fixed contribution,
  rounds = members, every member receives exactly once.
- **Bond first.** Joining means posting a bond of one contribution *and*
  committing `keccak256(secret, you)` in the same transaction.
- **Order nobody can steer.** After everyone joined, members reveal. The
  Fisher–Yates shuffle seed mixes every reveal — or the commitment itself for
  anyone who refuses to reveal, so silence can neither stall nor steer the
  circle. The organizer committed nothing and knows nothing; as long as one
  member picked a random secret, no party could predict or grind the order.
  Anyone can recompute the shuffle from the published seed (a test does).
- **Permissionless payout.** Allowed when all contributed, or after the round
  deadline. Missing contributions are topped up from the defaulter's bond as
  far as it lasts, the defaulter is marked on-chain, and any shortfall is
  emitted in the event instead of hidden.
- **Bonds come back.** Pull-based `claimBond()` after the circle finishes, or
  after an unfilled circle is cancelled.
- **No privileged functions.** No owner, no pause, no withdraw, no reorder, no
  upgrade. `organizer` is stored only so everyone can see who deployed it.
  Reentrancy guard, checks-effects-interactions, exact-amount contributions.

### The honest limit

A bond of one contribution covers **one** missed round in full. It does not
cover repeated defaults by the same member: the second missed round is short
by that contribution, and later recipients bear it. This is proven by a test
named `testRepeatedDefaultIsNOTFullyCovered`, stated in the UI, and is the
main thing the February insurance pool is meant to fix. A circle is still a
social group — this removes the custodian and prices the first betrayal, it
does not make strangers trustworthy.

Other v0 limits: one circle per deployment (no factory), members need gas and
an ERC-20 approval, fixed schedule, no late fees, no reputation, English UI,
unaudited, testnet intent only.

## USDG, verified rather than assumed

Checked on-chain 17 Dec 2026 against Paxos documentation:

| Network | USDG | Notes |
|---|---|---|
| Arbitrum Sepolia (421614) | `0xFFC95faa3d63Cde504a05B567C600B78C0b41892` | Paxos test USDG; live `symbol()="USDG"`, `name()="Global Dollar"`, `decimals()=6` |
| Arbitrum One (42161) | `0x004B506865409877C9fA29bfb1ebA929984B9bbC` | Production USDG per Paxos docs; **not used here, no mainnet transaction made** |

The token address is a constructor argument, never hard-coded, so mainnet is
an address change. `src/MockUSDG.sol` is a clearly labelled local test token
(`dUSDG`, "Demo Dollar (not USDG)") and is never presented as USDG.

## Proof

```bash
forge test -v                                   # 20 unit/fuzz tests + 1 opt-in fork test
FORK=1 forge test --match-contract ForkUSDG -vv # full circle vs REAL test USDG
```

- **20 tests pass** (Foundry, solc 0.8.24, no external dependencies): full
  circle netting to zero, order recomputable from seed, reveal refusal cannot
  stall, wrong secret, one default covered in full, repeated default *not*
  covered, ghost-after-winning, organizer has no powers and receives nothing,
  double contribution / double payout / double bond claim, non-member, early
  payout, bond locked while active, unfilled-circle refund, constructor
  guards, a reentrant token that tries to re-enter `payout()` mid-transfer,
  and a 64-run fuzz test asserting no funds are stranded or created.
- **Fork integration test passes**: a complete 4-member circle, including a
  default covered by bond, executed against the real Paxos test-USDG contract
  on a fork of Arbitrum Sepolia. Balances are set on the local fork only —
  integration proof, not a live deployment and not real funds.

## Deployment status

**Not deployed live as of 17 Dec 2026, and here is exactly why:** the testnet
wallet available to this project (`0xB78d5c90872bcAa1f5A10F2e44320C94C157FbAd`)
holds **0 ETH on Arbitrum Sepolia and 0 on Ethereum Sepolia** (checked live).
The public Arbitrum Sepolia faucets checked (QuickNode, Alchemy, Chainlink)
are interactive web flows, and this build environment has no live browser
session to complete one; the project also runs on a strict $0 budget — no
purchased gas, no KYC. `script/Deploy.s.sol` is ready and defaults to real test USDG; deploy
is the first February task once faucet gas lands, and the address and
transaction will be published here then. No address is claimed before that.

## Demo

`index.html` — one page, no login, no wallet. Run a five-person São Paulo +
Jakarta circle, make the first winner ghost, and watch the bond cover the pot
once and the shortfall appear honestly the second time. Demo names and money
are labelled as simulation; the page also does a live read-only RPC check that
Paxos test USDG exists on Arbitrum Sepolia.

## Why Arbitrum

A weekly 100 USDG circle dies if a contribution costs dollars in fees or takes
minutes to confirm in front of the group. Arbitrum's low fees and fast
confirmation make small, frequent, social payments plausible, USDG is natively
issued in the ecosystem, and Orbit chains are the natural home if a
cooperative ever wants its own circle chain with sponsored gas.

## Files

- `src/ArisanCircle.sol` — the circle · `src/MockUSDG.sol` — local test token
- `test/ArisanCircle.t.sol` — 20 tests · `test/ForkUSDG.t.sol` — real-USDG fork
- `script/Deploy.s.sol` — ready deploy · `index.html` — demo
- `RULES.md` — buildathon rules, existing-project status, February plan
- `AI_USAGE.md` — what AI did

Unaudited baseline. Do not put real savings in v0.
