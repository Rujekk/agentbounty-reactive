# Demo video script — AgentBounty (target 2:30, hard limit 3:00)

Record after the runbook's demo loop has executed once, so every screen
shows real transactions. Two browser tabs (lasna.reactscan.net,
sepolia.etherscan.io / sepolia.basescan.org) and one terminal.

| Time | Screen | Narration (key points) |
|---|---|---|
| 0:00–0:20 | Title card / README top | "Paying AI agents today needs a trusted server watching for finished work. AgentBounty deletes the server: the payment rule lives on-chain." |
| 0:20–0:45 | README architecture diagram | Walk the loop: bounty locked on Sepolia → proof anchored on Base Sepolia → Reactive contract on Lasna → callback pays the agent on Sepolia. "No bot runs anywhere in this diagram." |
| 0:45–1:10 | Terminal + Sepolia Etherscan | Show the `postTask` transaction: 0.01 ETH locked, agent named, deadline set. Show the escrow balance. |
| 1:10–1:35 | Terminal + Base Sepolia explorer | Show the agent's `submitProof` transaction — a different chain, a different party. Emphasize: "This is the last human/agent action. Everything after this is the network." |
| 1:35–2:05 | lasna.reactscan.net, controller page | Show the reactive transaction that fired by itself, the subscription that triggered it, and the Callbacks tab moving Requested → Posted. Point at the ~seconds latency of the full loop. |
| 2:05–2:25 | Sepolia Etherscan, escrow + agent address | Show the `TaskReleased` event and the agent's balance: before → after (+0.01 ETH). "The agent never sent a transaction on Sepolia. It was paid by a rule, not by an operator." |
| 2:25–2:30 | Terminal: `forge test` summary | "24 tests cover the whole loop and every guard. Repo link in the submission." |

Tips: pre-load every explorer page before recording; keep tx hashes from
the runbook's Step 9 in a scratch file; blur nothing (all keys are testnet
burners, but never show key files themselves).
