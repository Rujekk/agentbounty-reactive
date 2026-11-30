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

- **Public repository:** _TODO after GitHub step below_ —
  suggested: https://github.com/Rujekk/agentbounty-reactive
- **Deployed contracts:** _fill from README table after deployment_
  - ProofRegistry (Base Sepolia): _pending_
  - AgentBountyReactive (Reactive Lasna): _pending_
  - TaskEscrow (Ethereum Sepolia): _pending_
- **Full-loop transaction hashes:** _fill after deployment_
  - postTask (Sepolia): _pending_
  - submitProof (Base Sepolia): _pending_
  - reactive tx (Lasna): _pending_
  - release callback (Sepolia): _pending_
- **Demo video (< 3 min):** _record per DEMO.md, upload to YouTube, paste link_
- **Team:** solo — elsanani

## Remaining manual steps (in order)

1. **Fund the deployer** — see `DEPLOY-RUNBOOK.md` Step 0 (CAPTCHA-gated
   faucet / any Sepolia ETH transfer of ≥0.15, ideally 0.3 ETH, to
   `0xB9BB116D2b5BcE9737b35a78F4431fca64cd5347`). Then tell the agent
   "Reactive funds landed" and the scripted deployment + demo loop
   (runbook Steps 1–9) runs automatically, filling every _pending_ field
   above.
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
