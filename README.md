# AgentBounty — Cross-Chain AI Agent Bounty & Task Escrow

**Reactive Omni Buildathon · Track: Reactive Meets AI**

AgentBounty is a bounty escrow for autonomous AI agents that settles itself.
A poster locks a bounty on Ethereum Sepolia. An AI agent does the work and
anchors a proof of its deliverable on Base Sepolia. The moment the proof
lands, a Reactive Smart Contract on Reactive Lasna releases the payment back
on Sepolia — **no keeper, no bot, no bridge relayer, no claim transaction**.
The network is the backend.

Built entirely during the Reactive Omni Buildathon (Nov 5 – Dec 5, 2026).

---

## Why this exists

Paying autonomous agents today means trusting an off-chain operator: a
server watches for "work done" and then sends the payment. That server is a
single point of failure, censorship, and theft. AgentBounty replaces it with
an on-chain rule: *if a proof appears there, pay here.* Reactive Network's
event subscriptions and callbacks execute that rule natively, at ~1s block
times, across chains.

## How it works

```mermaid
sequenceDiagram
    participant P as Poster (Sepolia)
    participant E as TaskEscrow (Sepolia)
    participant A as AI Agent (Base Sepolia)
    participant R as ProofRegistry (Base Sepolia)
    participant X as AgentBountyReactive (Lasna)
    participant S as Reactive System Contract

    P->>E: postTask(agent, specHash, deadline) + bounty
    Note over E: bounty locked · TaskPosted
    A->>R: submitProof(taskId, proofHash, evidenceURI)
    Note over R: ProofSubmitted(taskId, agent, proofHash)
    S->>X: react(LogRecord) — onlySystem
    X->>S: requestCallbackV_1_0(chainId=Sepolia, recipient=Escrow, payload=release(...))
    S-->>E: callback via Sepolia Callback Proxy
    E->>A: bounty paid · TaskReleased
```

1. **Post** — `TaskEscrow.postTask()` locks the bounty and names the one
   agent allowed to earn it, the task spec hash, and a refund deadline.
2. **Work & prove** — the agent performs the task off-chain (research,
   code, analysis — anything an LLM agent produces) and calls
   `ProofRegistry.submitProof()` with the hash of its deliverable and an
   evidence URI. The registry is single-shot per task and takes the agent
   identity from `msg.sender`, so proofs cannot be spoofed or swapped.
3. **React** — `AgentBountyReactive` is subscribed to `ProofSubmitted`. The
   system contract delivers the log to `react()` (guarded by `onlySystem`),
   which requests a callback to the origin chain.
4. **Release** — the Sepolia callback proxy delivers `release()` to the
   escrow. Two checks authenticate it: the caller must be the proxy
   (`onlyServiceProvider`) and the address the network injected into the
   payload must be our reactive contract (`onlyCallbackSender`). The escrow
   then verifies the proof's agent matches the assignment and pays out —
   exactly once.
5. **Refund safety** — if no proof arrives before the deadline, the poster
   reclaims the full bounty with `refund()` (timestamp-based).

## Contracts

| File | Contract | Chain | Role |
|---|---|---|---|
| `src/OriginContract.sol` | `TaskEscrow` | Ethereum Sepolia (11155111) | Bounty escrow; callback recipient (`AbstractCallback`) |
| `src/DestinationExecutor.sol` | `ProofRegistry` | Base Sepolia (84532) | Single-shot proof anchor; emits `ProofSubmitted` |
| `src/ReactiveController.sol` | `AgentBountyReactive` | Reactive Lasna (5318007) | The RSC: subscribes, reacts, requests the release callback |
| `src/base/` | `AbstractReactive`, `AbstractCallback`, `AbstractPayer` | — | Minimal local implementations of the documented reactive-lib-omni surface (see note below) |
| `src/interfaces/` | `ISystemContract`, `IReactive`, `IPayable` | — | Documented Omni interface surface |
| `test/ReactiveEndToEnd.t.sol` | 24 tests + mocks | local | Full loop and every guard, incl. a mock system contract etched at the real system address |
| `script/DeployAndSubscribe.s.sol` | stepwise deploy + demo driver | all | `DEPLOY_STEP` 1–6, see `DEPLOY-RUNBOOK.md` |

**Note on the library:** the project is deliberately dependency-free. The
base contracts in `src/base/` are minimal local implementations of the
behaviour documented for `reactive-lib-omni` (dev.reactive.network), written
for this repo so it builds offline with zero external packages. They are
interface-compatible with the live system contract and callback proxies —
the deployed fee-accounting surface (`debt()`, `reserves()`,
`_gasPriceCoeffPer1000()`, `_extraGas()`) was probed on Lasna and Sepolia
and matches the documentation exactly.

### Security model (Omni guards)

Reactive Omni retired the legacy RVM model; its guards are stronger and
simpler, and this protocol uses exactly the documented pair on each side:

- **Reactive side — `onlySystem`:** `react()` accepts calls only from the
  system contract (`0x8888888888888888888888888888888888888888`), the Omni
  successor of `vmOnly`. Nobody can fabricate a log record.
- **Destination side — `onlyServiceProvider` + `onlyCallbackSender`:** the
  Omni successor of `rvmIdOnly`. The first proves the call came through the
  chain's callback proxy; the second proves it originated from *our*
  reactive contract (whose address the network itself injects into the
  payload). Both addresses are immutable.
- **Value safety:** single-shot release, agent-identity binding between the
  proof event and the task assignment, checks-effects-interactions on every
  payout, and a poster refund path after the deadline.

### Trust model — stated plainly

The proof hash *commits* the agent to a specific deliverable (hash +
evidence URI, anchored forever, single-shot). Whether the work is *good*
is verified by the poster against the anchored evidence — the same way a
human escrow works, except the settlement itself needs no operator. A
production version would add an optimistic dispute window before release;
for this buildathon MVP the release is immediate, which is also what makes
the full loop demonstrable end-to-end in seconds.

## Funding & fees (how the machine pays for itself)

Per the documented Reactive economy: the reactive contract is billed in
lREACT for each reaction, the callback contract in Sepolia ETH for each
delivered callback. Charges consume **reserves** first (credited via
`depositTo()`), so the deploy script pre-funds (amounts as deployed on
2026-11-30, scaled down from the runbook defaults to fit the 0.05 ETH
actually raised — one full loop costs ≈0.0152 lREACT + ≈0.00000007 ETH,
so these reserves cover many more loops):

- `AgentBountyReactive`: 1.8 lREACT of system reserves + 0.1 lREACT balance.
- `TaskEscrow`: 0.01 ETH of callback-proxy reserves + 0.001 ETH balance.

A contract whose debt exceeds zero goes silent until settled; both
contracts expose `coverDebt()` so anyone can revive them from their own
balance.

## Tests

```bash
forge build
forge test
```

**24 tests, all passing**, covering: subscription wiring at deployment;
task posting (lock, fields, zero-bounty and past-deadline rejection);
proof anchoring (single-shot, empty-hash rejection); `react()` callback
construction (chain, recipient, gas limit, payload bytes decoded and
checked field-by-field); rejection of non-system callers; silent ignoring
of foreign-chain / wrong-contract / wrong-topic logs (reverting would
still bill the contract on the real network); the full end-to-end release;
wrong-sender, wrong-agent, direct-call, unknown-task and double-release
rejection; the refund path (after deadline, poster-only, release blocked
afterwards); and the payer plumbing (`pay()` provider-only, `coverDebt()`).

## Deployment

Network parameters (verified from dev.reactive.network, 2026-11-30):

| Network | Chain ID | RPC | System / Proxy |
|---|---|---|---|
| Reactive Lasna | 5318007 | https://lasna-rpc.rnk.dev/ | System `0x8888888888888888888888888888888888888888` |
| Ethereum Sepolia | 11155111 | https://ethereum-sepolia-rpc.publicnode.com | Callback proxy `0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4` |
| Base Sepolia | 84532 | https://sepolia.base.org | Callback proxy `0x476F44b11F5C942c58f4c8E3d0300E5710743585` |

Testnet lREACT comes from the Reactive faucet contracts (send Sepolia ETH,
receive ≈105 lREACT per ETH — rate observed on-chain 2026-11-30):
`0x9b9BB25f1A81078C544C829c5EB7822d747Cf434`
on Ethereum Sepolia, `0x2afaFD298b23b62760711756088F75B7409f5967` on Base
Sepolia.

### Deployed addresses & proof transactions

> Status: **DEPLOYED AND VERIFIED LIVE on 2026-11-30.** The full loop ran
> autonomously end-to-end: proof anchored on Base Sepolia → reactive
> transaction on Lasna (`reactions() == 1`) → release callback on Sepolia →
> the agent's Sepolia balance went 0 → 0.01 ETH with no further human
> transaction. Funding path actually used: 0.05 Sepolia ETH to the deployer
> (`0xB9BB116D2b5BcE9737b35a78F4431fca64cd5347`); 0.022 ETH converted to
> 2.31 lREACT via the on-chain faucet (`request()` tx
> `0xc38e2b9388b2574c54f8c12c1ac7bc05c36211f7c8410cb29a16c7239047cc39`);
> 0.004 ETH bridged to Base Sepolia via the OptimismPortal
> `depositTransaction` (tx
> `0x9d1ef6e207bac14db0e6b156265887418d826204b2f915b492fbb3a6039f0a56` —
> the L1StandardBridge `depositETHTo` route currently reverts on Sepolia,
> the portal route is the canonical fallback). Reserve amounts in the
> deploy script were scaled down accordingly (see "Funding & fees").

| Contract | Address | Deploy tx |
|---|---|---|
| ProofRegistry (Base Sepolia) | `0xc860d77d1ef2a435e697a54a6d6215194c8083d8` | `0x0294fc8789b592f1bda61e6dea0cd210114e7d1ed876f92b8cc3bb8855861d6f` |
| AgentBountyReactive (Lasna) | `0xb2a682dc30ba9e3d1dac88ed9e3a31364dddd240` | `0x31ceab593b30307495aa0c375e54f6475de31c6bc61f8ec9496e32427fb6928d` |
| TaskEscrow (Sepolia) | `0x1630b1c1b5896b57de3ac19b6adae6d1ab3e5451` | `0x871630030e49885b22365e3eaf323421c04d69b94e32d85944488427d8f374cb` |

Supporting deployment transactions: RSC reserves `depositTo` (Lasna)
`0x0b44153066a77977473a3c35595e4dd583475e530d5c69f98c9e60c038d6a04c`;
escrow proxy reserves `depositTo` (Sepolia)
`0x61ffa5a09e71253cef61619a29a06e08b1b40cff54e359a10055f1e62cf45d40`;
`setEscrow` wiring (Lasna)
`0x3e6522201f2abd8a23f980bc633aae81ff65b9f76dff6b44731af821463c38c8`;
agent funding (Base Sepolia)
`0x9b31006e05174a69ece134d8cf5f2fb3dcb2e3bc1c2a2b4a957fd80536d4625c`.

| Demo loop step | Chain | Tx |
|---|---|---|
| postTask (0.01 ETH bounty) | Sepolia | `0x92c05d1f99e30e8309e5bf54e9aee41f2ae5c090251b559d54c309e06ddf328f` |
| submitProof | Base Sepolia | `0x89951fcc9049d820d87b45fbc3982d57ab7f4b3cb1978ce210a6c8553a8b7afa` |
| reactive transaction | Lasna | `0xeb7d508f78493fd1769f4c4ea69a1d8b916b705c8e0415301cf9dfdb8458726d` |
| release callback | Sepolia | `0xe36bf9b2a43bd806adfb1fc5039d02e57188f6a677d349ef4841a2c123e635d0` |

Verified post-loop state: `AgentBountyReactive.reactions() == 1`;
`TaskEscrow.tasks(1)` shows `released == true` and the anchored proof hash
`0x6c70cd997cd4016c13fc718c67dac143b4cb61ea378901efd118c8f0599f371c`;
agent Sepolia balance `0.01 ETH` (was 0); both fee accounts at `debt == 0`
with reserves barely touched (1.7848 lREACT / 0.0099999999 ETH remaining).

## Keys & safety

- Testnet only. No mainnet transactions, no real funds, ever.
- Two fresh burner keypairs were generated for this project (deployer/
  poster and agent). Their keys live **outside** this repository in
  mode-600 files (`~/workspace/.reactive-deployer.key`,
  `~/workspace/.reactive-agent.key`), are referenced only via environment
  variables, and are never committed or printed. `.env` is gitignored;
  `.env.example` documents every variable.
- The deployer doubles as the demo poster; the agent is a separate address
  so the demo shows value moving between distinct parties.

## Repository layout

```text
reactive-omni-buildathon/
├── src/
│   ├── OriginContract.sol        # TaskEscrow (origin chain, callback recipient)
│   ├── ReactiveController.sol    # AgentBountyReactive (Lasna RSC)
│   ├── DestinationExecutor.sol   # ProofRegistry (execution chain)
│   ├── base/                     # AbstractReactive / AbstractCallback / AbstractPayer
│   └── interfaces/               # ISystemContract / IReactive / IPayable
├── test/
│   └── ReactiveEndToEnd.t.sol    # 24 tests, event -> react -> callback + guards
├── script/
│   └── DeployAndSubscribe.s.sol  # DEPLOY_STEP 1-6: deploy, wire, demo
├── .env.example
├── DEPLOY-RUNBOOK.md             # exact post-funding deployment commands
├── DEMO.md                       # <3-minute demo video script
├── SUBMISSION.md                 # DoraHacks submission package
└── README.md
```

## License

MIT (contracts carry SPDX identifiers; the vendored base/interface files
are original minimal implementations written for this project).
