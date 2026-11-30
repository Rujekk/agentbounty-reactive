# DoraHacks Submission Package — AgentBounty

**Hackathon:** Reactive Omni Buildathon — https://dorahacks.io/hackathon/reactive-omni-buildathon
**Verified facts (official blog + DoraHacks, 2026-11-30):** prize pool
**$5,500 in REACT** across three tracks (not $6,000); submissions close
**December 5, 2026, 20:00 UTC**; entries are judged 1–5 on Execution,
Integration, Usefulness, Craft. **Execution is a hard gate: entries without
on-chain reactive transactions and callbacks are not scored further** —
which is why deployment (runbook) must finish before submitting.

## Field-by-field content (ready to paste)

- **Project name:** AgentBounty
- **Track:** Reactive Meets AI ($1,000 first place)
  _(Also fits "Set It and Forget It" thematically — pick ONE at submission;
  Reactive Meets AI is the natural home because the worker in the loop is an
  autonomous AI agent.)_
- **Tagline:** A bounty escrow for AI agents that pays itself — proof on one
  chain, payment on another, zero keepers.
- **Description:**

  > AgentBounty is a cross-chain bounty & task escrow for autonomous AI
  > agents, settled entirely by a Reactive Smart Contract.
  >
  > A poster locks a bounty in TaskEscrow on Ethereum Sepolia, naming the
  > agent, the task spec hash, and a refund deadline. The agent — an
  > autonomous AI worker — completes the task and anchors the hash of its
  > deliverable in ProofRegistry on Base Sepolia. AgentBountyReactive, a
  > reactive contract on Reactive Lasna subscribed to that event, reacts
  > the moment the proof lands and requests a callback that releases the
  > escrow to the agent back on Sepolia.
  >
  > There is no server, keeper bot, or bridge relayer anywhere in the loop:
  > the network watches, decides, and pays. Release is authenticated by the
  > Omni guard pair (onlyServiceProvider + onlyCallbackSender), bound to
  > the assigned agent, and single-shot; if no proof arrives by the
  > deadline, the poster refunds in full.
  >
  > The repo is dependency-free Foundry: 3 protocol contracts, minimal
  > local implementations of the documented reactive-lib-omni bases, a
  > stepwise deploy/demo script, and 24 passing tests that simulate the
  > full event → react() → callback loop against a mock system contract
  > etched at the real system address.

- **Public repository:** https://github.com/Rujekk/agentbounty-reactive
  (PUBLIC, verified 2026-11-30)
- **Deployed contracts:** (live since 2026-11-30; full loop verified on-chain)
  - ProofRegistry (Base Sepolia): `0xc860d77d1ef2a435e697a54a6d6215194c8083d8`
  - AgentBountyReactive (Reactive Lasna): `0xb2a682dc30ba9e3d1dac88ed9e3a31364dddd240`
  - TaskEscrow (Ethereum Sepolia): `0x1630b1c1b5896b57de3ac19b6adae6d1ab3e5451`
- **Full-loop transaction hashes:**
  - postTask (Sepolia): `0x92c05d1f99e30e8309e5bf54e9aee41f2ae5c090251b559d54c309e06ddf328f`
  - submitProof (Base Sepolia): `0x89951fcc9049d820d87b45fbc3982d57ab7f4b3cb1978ce210a6c8553a8b7afa`
  - reactive tx (Lasna): `0xeb7d508f78493fd1769f4c4ea69a1d8b916b705c8e0415301cf9dfdb8458726d`
  - release callback (Sepolia): `0xe36bf9b2a43bd806adfb1fc5039d02e57188f6a677d349ef4841a2c123e635d0`
  - Proof of effect: `reactions() == 1`; task #1 `released == true`; agent
    Sepolia balance 0 → 0.01 ETH, no human transaction after the proof.
- **Demo video (< 3 min):** produced 2026-11-30 — `demo/demo-video.mp4`
  (2:34, 1080p, English narration, real test output + live tx hashes);
  attach the file to the BUIDL form if it accepts uploads, otherwise
  upload unlisted to YouTube and paste the link.
- **Team:** solo — elsanani

## Remaining manual steps (in order)

1. **Fund the deployer + deploy — ✅ DONE (2026-11-30).** The deployer was
   funded with 0.05 Sepolia ETH; the full scripted deployment + demo loop
   (runbook Steps 1–9, with reserve amounts scaled to the budget and the
   Base Sepolia bridge routed via the OptimismPortal after
   `depositETHTo` reverted) executed end-to-end and the loop verified
   on-chain — every field above is filled with real values.
2. **Publish the repo** — the project is a committed local git repo at
   `~/workspace/reactive-omni-buildathon`. Create a public repo named
   `agentbounty-reactive` under github.com/Rujekk, then:
   `cd ~/workspace/reactive-omni-buildathon && git remote add origin https://github.com/Rujekk/agentbounty-reactive.git && git push -u origin main`
   (Or run `gh auth login` once and the agent can create + push it.)
3. **Record the demo video** per `DEMO.md` (needs a screen recorder;
   ~2:30). Upload unlisted/public to YouTube.
4. **Submit on DoraHacks** — log in as syngnaniii at
   https://dorahacks.io/hackathon/reactive-omni-buildathon , register for
   the hackathon if not already, choose **Submit BUIDL**, pick the
   **Reactive Meets AI** track, and paste the fields above. Deadline:
   **Dec 5, 2026, 20:00 UTC** (= Dec 6, 04:00 WITA).
