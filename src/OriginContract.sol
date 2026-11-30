// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "./interfaces/IPayable.sol";
import { AbstractCallback } from "./base/AbstractCallback.sol";

/// @title TaskEscrow — origin-chain bounty escrow for autonomous AI agents.
/// @notice Deployed on the origin chain (Ethereum Sepolia in the reference
///         deployment). A poster locks a bounty for a named agent; when the
///         agent anchors its proof on the execution chain, the reactive
///         contract on Reactive Lasna requests a callback to `release()`
///         here, and the bounty is paid — automatically, with no keeper,
///         bot, or manual claim transaction.
///
///         This contract is the callback recipient of the flow, so it
///         inherits AbstractCallback: `release()` is guarded by
///         `onlyServiceProvider` (caller must be this chain's callback
///         proxy) AND `onlyCallbackSender` (the address the network injects
///         into the first payload slot must be our reactive contract).
///         Those two checks are the Omni successors of the legacy
///         `rvmIdOnly` pattern.
///
///         Safety rails:
///         - Release pays only the agent the task was assigned to; the agent
///           identity travels inside the authenticated callback and is
///           checked against the stored assignment.
///         - Release is single-shot: a task can never pay out twice.
///         - If no proof arrives before the deadline, the poster can refund
///           in full (timestamp-based, per current testnet guidance).
///         - Callback fees are drawn from reserves credited via the proxy's
///           `depositTo()` first, so escrowed bounties are not the fee float
///           in normal operation (see README, "Funding").
contract TaskEscrow is AbstractCallback {
    struct Task {
        address poster;
        address agent;
        uint256 amount;
        bytes32 specHash;
        uint256 deadline;
        bool released;
        bool refunded;
        bytes32 proofHash;
    }

    /// @notice taskId => task. IDs start at 1; 0 means "no such task".
    mapping(uint256 => Task) public tasks;

    /// @notice Next task ID to assign.
    uint256 public nextTaskId = 1;

    event TaskPosted(
        uint256 indexed taskId,
        address indexed poster,
        address indexed agent,
        uint256 amount,
        bytes32 specHash,
        uint256 deadline
    );
    event TaskReleased(uint256 indexed taskId, address indexed agent, uint256 amount, bytes32 proofHash);
    event TaskRefunded(uint256 indexed taskId, address indexed poster, uint256 amount);

    error ZeroBounty();
    error ZeroAgent();
    error DeadlineInPast();
    error UnknownTask(uint256 taskId);
    error AlreadyReleased(uint256 taskId);
    error AlreadyRefunded(uint256 taskId);
    error AgentMismatch(uint256 taskId, address expected_, address actual_);
    error NotPoster(uint256 taskId);
    error DeadlineNotReached(uint256 taskId);
    error PayoutFailed(uint256 taskId);

    /// @param callbackProxy_    Callback proxy on this chain
    ///                          (Ethereum Sepolia: 0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4).
    /// @param reactiveContract_ The AgentBountyReactive contract on Lasna —
    ///                          the only reactive contract whose callbacks
    ///                          this escrow accepts. Immutable: deploy the
    ///                          reactive contract first (see README).
    constructor(IPayable callbackProxy_, address reactiveContract_)
        payable
        AbstractCallback(callbackProxy_, reactiveContract_)
    {}

    /// @notice Post a task and lock its bounty.
    /// @param agent_    The agent assigned to the task. Only this agent's
    ///                  anchored proof can release the bounty.
    /// @param specHash_ Hash of the task specification (brief, repo, prompt…).
    /// @param deadline_ Unix timestamp after which the poster may refund.
    /// @return taskId The newly created task's ID.
    function postTask(address agent_, bytes32 specHash_, uint256 deadline_) external payable returns (uint256 taskId) {
        if (msg.value == 0) revert ZeroBounty();
        if (agent_ == address(0)) revert ZeroAgent();
        if (deadline_ <= block.timestamp) revert DeadlineInPast();

        taskId = nextTaskId++;
        tasks[taskId] = Task({
            poster: msg.sender,
            agent: agent_,
            amount: msg.value,
            specHash: specHash_,
            deadline: deadline_,
            released: false,
            refunded: false,
            proofHash: bytes32(0)
        });
        emit TaskPosted(taskId, msg.sender, agent_, msg.value, specHash_, deadline_);
    }

    /// @notice Release a task's bounty to its agent. CALLBACK ONLY.
    /// @dev The first parameter is a placeholder in the payload built by the
    ///      reactive contract: Reactive Network overwrites it with the
    ///      reactive contract's own address before delivery, and
    ///      `onlyCallbackSender` verifies it. `agent_` is the agent that
    ///      anchored the proof on the execution chain; it must match the
    ///      task's assigned agent.
    function release(address reactive_, uint256 taskId_, bytes32 proofHash_, address agent_)
        external
        onlyServiceProvider
        onlyCallbackSender(reactive_)
    {
        Task storage task = tasks[taskId_];
        if (task.poster == address(0)) revert UnknownTask(taskId_);
        if (task.released) revert AlreadyReleased(taskId_);
        if (task.refunded) revert AlreadyRefunded(taskId_);
        if (agent_ != task.agent) revert AgentMismatch(taskId_, task.agent, agent_);

        uint256 amount = task.amount;
        task.amount = 0;
        task.released = true;
        task.proofHash = proofHash_;

        (bool success,) = payable(task.agent).call{ value: amount }("");
        if (!success) revert PayoutFailed(taskId_);

        emit TaskReleased(taskId_, task.agent, amount, proofHash_);
    }

    /// @notice Reclaim the bounty of a task whose deadline passed without a
    ///         release. Poster only.
    function refund(uint256 taskId_) external {
        Task storage task = tasks[taskId_];
        if (task.poster == address(0)) revert UnknownTask(taskId_);
        if (msg.sender != task.poster) revert NotPoster(taskId_);
        if (task.released) revert AlreadyReleased(taskId_);
        if (task.refunded) revert AlreadyRefunded(taskId_);
        if (block.timestamp <= task.deadline) revert DeadlineNotReached(taskId_);

        uint256 amount = task.amount;
        task.amount = 0;
        task.refunded = true;

        (bool success,) = payable(task.poster).call{ value: amount }("");
        if (!success) revert PayoutFailed(taskId_);

        emit TaskRefunded(taskId_, task.poster, amount);
    }

    /// @notice Settles outstanding callback-proxy debt from this contract's
    ///         own balance. Anyone may call it: paying the escrow's debt can
    ///         only help it resume receiving callbacks.
    function coverDebt() external {
        _coverDebt();
    }
}
