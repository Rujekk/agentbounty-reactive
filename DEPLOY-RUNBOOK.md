# Deploy Runbook — AgentBounty

Everything below runs **after** the single manual funding step. All keys are
testnet-only burners stored outside the repo; load them into the shell env
(they are never printed by these commands beyond forge's own sender logs).

```bash
export PATH="$HOME/workspace/tools/foundry:$PATH"
cd ~/workspace/reactive-omni-buildathon
export DEPLOYER_PRIVATE_KEY=$(cat ~/workspace/.reactive-deployer.key)
export AGENT_PRIVATE_KEY=$(cat ~/workspace/.reactive-agent.key)
export DEPLOYER=0xB9BB116D2b5BcE9737b35a78F4431fca64cd5347
export AGENT_ADDRESS=0xbee8fDD09167cAfBD8C9d12b60Cd9c41ACb6B16B
export LASNA_RPC=https://lasna-rpc.rnk.dev/
export SEPOLIA_RPC=https://ethereum-sepolia-rpc.publicnode.com
export BASE_SEPOLIA_RPC=https://sepolia.base.org
```

## Step 0 — MANUAL (human, ~2 minutes): fund the deployer with Sepolia ETH

The deployer needs **≥ 0.15 Sepolia ETH (0.3 recommended)** at
`0xB9BB116D2b5BcE9737b35a78F4431fca64cd5347`.

Public Sepolia faucets are CAPTCHA-gated (e.g. https://sepolia-faucet.pk910.de
requires its captcha before mining can start), so a human must either
complete a faucet flow to that address or transfer Sepolia ETH from any
existing testnet balance. Nothing else in this runbook needs a human.

Verify: `cast balance $DEPLOYER --rpc-url $SEPOLIA_RPC`

## Step 1 — Buy lREACT from the Reactive faucet contract (0.15 ETH → 15 lREACT)

```bash
cast send 0x9b9BB25f1A81078C544C829c5EB7822d747Cf434 \
  --rpc-url $SEPOLIA_RPC --private-key $DEPLOYER_PRIVATE_KEY \
  "request(address)" $DEPLOYER --value 0.15ether
cast balance $DEPLOYER --rpc-url $LASNA_RPC   # expect 15 lREACT (15e18)
```

## Step 2 — Put ETH on Base Sepolia (bridge 0.03 ETH) and fund the agent

Verify the current Base Sepolia L1StandardBridge proxy address in the Base
docs (docs.base.org — "Base Sepolia" network info) before sending; the
long-standing proxy is `0xfd0Bf71F60660E2f608ed56e1659C450eB113120`.
**Do not send if the docs show a different address.**

```bash
cast send <L1_STANDARD_BRIDGE_PROXY> --rpc-url $SEPOLIA_RPC \
  --private-key $DEPLOYER_PRIVATE_KEY \
  "depositETHTo(address,uint256,bytes)" $DEPLOYER 200000 0x --value 0.03ether
# wait ~1-3 minutes, then:
cast balance $DEPLOYER --rpc-url $BASE_SEPOLIA_RPC
cast send $AGENT_ADDRESS --rpc-url $BASE_SEPOLIA_RPC \
  --private-key $DEPLOYER_PRIVATE_KEY --value 0.005ether
```

## Step 3 — Deploy ProofRegistry (Base Sepolia) → DEPLOY_STEP 1

```bash
DEPLOY_STEP=1 forge script script/DeployAndSubscribe.s.sol \
  --rpc-url $BASE_SEPOLIA_RPC --broadcast
# read the deployed address from broadcast/DeployAndSubscribe.s.sol/84532/run-latest.json
export PROOF_REGISTRY=<address from broadcast log>
```

## Step 4 — Deploy AgentBountyReactive (Lasna) → DEPLOY_STEP 2

Deploys the RSC (its constructor subscribes to `ProofSubmitted`), funds it
with 0.5 lREACT float and 8 lREACT of system reserves.

```bash
DEPLOY_STEP=2 PROOF_REGISTRY=$PROOF_REGISTRY forge script script/DeployAndSubscribe.s.sol \
  --rpc-url $LASNA_RPC --broadcast
export REACTIVE_CONTROLLER=<address from broadcast log>
# sanity checks:
cast call 0x8888888888888888888888888888888888888888 "reserves(address)(uint256)" $REACTIVE_CONTROLLER --rpc-url $LASNA_RPC
cast call $REACTIVE_CONTROLLER "reactions()(uint256)" --rpc-url $LASNA_RPC   # 0
```

## Step 5 — Deploy TaskEscrow (Sepolia) → DEPLOY_STEP 3

Deploys the escrow (authorized callback sender = the RSC), funds it with
0.01 ETH float and 0.03 ETH of callback-proxy reserves.

```bash
DEPLOY_STEP=3 REACTIVE_CONTROLLER=$REACTIVE_CONTROLLER forge script script/DeployAndSubscribe.s.sol \
  --rpc-url $SEPOLIA_RPC --broadcast
export TASK_ESCROW=<address from broadcast log>
cast call 0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4 "reserves(address)(uint256)" $TASK_ESCROW --rpc-url $SEPOLIA_RPC
```

## Step 6 — Wire the escrow into the controller (Lasna) → DEPLOY_STEP 4

```bash
DEPLOY_STEP=4 REACTIVE_CONTROLLER=$REACTIVE_CONTROLLER TASK_ESCROW=$TASK_ESCROW \
  forge script script/DeployAndSubscribe.s.sol --rpc-url $LASNA_RPC --broadcast
cast call $REACTIVE_CONTROLLER "escrow()(address)" --rpc-url $LASNA_RPC   # == $TASK_ESCROW
```

## Step 7 — DEMO: post the task (Sepolia) → DEPLOY_STEP 5

Locks a real 0.01 ETH bounty for the agent, 7-day deadline.

```bash
DEPLOY_STEP=5 TASK_ESCROW=$TASK_ESCROW AGENT_ADDRESS=$AGENT_ADDRESS \
  forge script script/DeployAndSubscribe.s.sol --rpc-url $SEPOLIA_RPC --broadcast
cast call $TASK_ESCROW "tasks(uint256)(address,address,uint256,bytes32,uint256,bool,bool,bytes32)" 1 --rpc-url $SEPOLIA_RPC
cast balance $AGENT_ADDRESS --rpc-url $SEPOLIA_RPC   # agent's "before" balance — record it
```

## Step 8 — DEMO: the agent submits its proof (Base Sepolia) → DEPLOY_STEP 6

From here on, **nobody sends anything**. The network does the rest.

```bash
DEPLOY_STEP=6 PROOF_REGISTRY=$PROOF_REGISTRY TASK_ID=1 \
  forge script script/DeployAndSubscribe.s.sol --rpc-url $BASE_SEPOLIA_RPC --broadcast
```

## Step 9 — Verify the autonomous loop actually closed

```bash
# Lasna: the controller reacted exactly once
cast call $REACTIVE_CONTROLLER "reactions()(uint256)" --rpc-url $LASNA_RPC   # 1
# Sepolia: the task is released and carries the proof hash
cast call $TASK_ESCROW "tasks(uint256)(address,address,uint256,bytes32,uint256,bool,bool,bytes32)" 1 --rpc-url $SEPOLIA_RPC
# The agent got paid without ever touching Sepolia:
cast balance $AGENT_ADDRESS --rpc-url $SEPOLIA_RPC   # before + 0.01 ETH
```

Find the reactive transaction and its callback record on
https://lasna.reactscan.net (search the controller address → Reactive
Executions / Callbacks), and the release transaction on Sepolia Etherscan
(the escrow's `TaskReleased` event). Record every address and tx hash in
the README tables and in `SUBMISSION.md`. If the callback is delayed,
inspect it with:

```bash
cast call 0x8888888888888888888888888888888888888888 \
  "getCallbacks(uint256)((uint256,address,uint256,uint256,uint256,bytes)[])" \
  <REACTIVE_TX_HASH> --rpc-url $LASNA_RPC
```

## Optional — verify sources on Sourcify (Lasna)

```bash
forge verify-contract --verifier sourcify --chain-id 5318007 \
  $REACTIVE_CONTROLLER AgentBountyReactive
```
