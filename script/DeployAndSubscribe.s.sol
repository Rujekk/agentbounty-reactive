// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "../src/interfaces/ISystemContract.sol";
import { IPayable } from "../src/interfaces/IPayable.sol";
import { AgentBountyReactive } from "../src/ReactiveController.sol";
import { TaskEscrow } from "../src/OriginContract.sol";
import { ProofRegistry } from "../src/DestinationExecutor.sol";

/// @notice Minimal script-cheatcode surface (forge-std free, like the tests).
interface ScriptVm {
    function startBroadcast(uint256 privateKey) external;
    function stopBroadcast() external;
    function envUint(string calldata name) external returns (uint256);
    function envAddress(string calldata name) external returns (address);
}

/// @title DeployAndSubscribe — stepwise deployment & demo driver.
/// @notice Run one step per chain with `forge script`, selecting the step via
///         the DEPLOY_STEP env var. Keys are passed via env vars populated
///         from key files OUTSIDE the repo — never hardcode a key here.
///
///   Step 1 (Base Sepolia, 84532):    deploy ProofRegistry.
///   Step 2 (Lasna, 5318007):         deploy AgentBountyReactive (subscribes
///                                    to ProofSubmitted in its constructor)
///                                    and credit its fee reserves.
///   Step 3 (Ethereum Sepolia):       deploy TaskEscrow (callback sender =
///                                    the reactive controller) and credit its
///                                    callback-proxy reserves.
///   Step 4 (Lasna):                  point the controller at the escrow.
///   Step 5 (Ethereum Sepolia):       DEMO — post task #1 with a real bounty.
///   Step 6 (Base Sepolia, agent key): DEMO — the agent submits its proof;
///                                    the release then happens by itself.
///
/// Required env per step: DEPLOYER_PRIVATE_KEY (steps 1–5),
/// AGENT_PRIVATE_KEY (step 6), PROOF_REGISTRY (2), REACTIVE_CONTROLLER (3),
/// TASK_ESCROW (4), TASK_ID (6).
contract DeployAndSubscribe {
    ScriptVm internal constant VM = ScriptVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    address internal constant SYSTEM_ADDR = 0x8888888888888888888888888888888888888888;
    address internal constant SEPOLIA_CALLBACK_PROXY = 0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4;

    uint256 internal constant EXEC_CHAIN = 84532; // Base Sepolia
    uint256 internal constant ORIGIN_CHAIN = 11155111; // Ethereum Sepolia

    function run() external {
        uint256 step = VM.envUint("DEPLOY_STEP");
        if (step == 1) _deployProofRegistry();
        else if (step == 2) _deployReactiveController();
        else if (step == 3) _deployTaskEscrow();
        else if (step == 4) _wireEscrow();
        else if (step == 5) _demoPostTask();
        else if (step == 6) _demoSubmitProof();
        else revert("unknown DEPLOY_STEP");
    }

    function _deployProofRegistry() internal {
        uint256 pk = VM.envUint("DEPLOYER_PRIVATE_KEY");
        VM.startBroadcast(pk);
        new ProofRegistry();
        VM.stopBroadcast();
    }

    function _deployReactiveController() internal {
        uint256 pk = VM.envUint("DEPLOYER_PRIVATE_KEY");
        address registry = VM.envAddress("PROOF_REGISTRY");
        VM.startBroadcast(pk);
        // 0.5 lREACT float in the contract + 8 lREACT of system reserves.
        AgentBountyReactive rsc = new AgentBountyReactive{ value: 0.5 ether }(EXEC_CHAIN, registry, ORIGIN_CHAIN);
        ISystemContract(SYSTEM_ADDR).depositTo{ value: 8 ether }(address(rsc));
        VM.stopBroadcast();
    }

    function _deployTaskEscrow() internal {
        uint256 pk = VM.envUint("DEPLOYER_PRIVATE_KEY");
        address rsc = VM.envAddress("REACTIVE_CONTROLLER");
        VM.startBroadcast(pk);
        // 0.01 ETH float in the contract + 0.03 ETH of callback-proxy reserves.
        TaskEscrow escrow = new TaskEscrow{ value: 0.01 ether }(IPayable(SEPOLIA_CALLBACK_PROXY), rsc);
        IPayable(SEPOLIA_CALLBACK_PROXY).depositTo{ value: 0.03 ether }(address(escrow));
        VM.stopBroadcast();
    }

    function _wireEscrow() internal {
        uint256 pk = VM.envUint("DEPLOYER_PRIVATE_KEY");
        address rsc = VM.envAddress("REACTIVE_CONTROLLER");
        address escrow = VM.envAddress("TASK_ESCROW");
        VM.startBroadcast(pk);
        AgentBountyReactive(payable(rsc)).setEscrow(escrow);
        VM.stopBroadcast();
    }

    function _demoPostTask() internal {
        uint256 pk = VM.envUint("DEPLOYER_PRIVATE_KEY");
        address escrow = VM.envAddress("TASK_ESCROW");
        address agent = VM.envAddress("AGENT_ADDRESS");
        bytes32 specHash = keccak256(
            "AgentBounty demo task #1: research the Reactive Omni Buildathon finalists and deliver a 1-page market summary (markdown) of the top 3 projects in the Reactive Meets AI track."
        );
        VM.startBroadcast(pk);
        TaskEscrow(payable(escrow)).postTask{ value: 0.01 ether }(agent, specHash, block.timestamp + 7 days);
        VM.stopBroadcast();
    }

    function _demoSubmitProof() internal {
        uint256 agentPk = VM.envUint("AGENT_PRIVATE_KEY");
        address registry = VM.envAddress("PROOF_REGISTRY");
        uint256 taskId = VM.envUint("TASK_ID");
        bytes32 proofHash = keccak256("agentbounty-demo-deliverable-v1: market summary of Reactive Meets AI finalists");
        VM.startBroadcast(agentPk);
        ProofRegistry(registry).submitProof(taskId, proofHash, "ipfs://agentbounty-demo/deliverable-v1.md");
        VM.stopBroadcast();
    }
}
