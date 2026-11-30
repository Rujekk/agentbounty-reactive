// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "./interfaces/ISystemContract.sol";
import { IReactive } from "./interfaces/IReactive.sol";
import { AbstractReactive } from "./base/AbstractReactive.sol";

/// @title AgentBountyReactive — the reactive controller of the AgentBounty protocol.
/// @notice Deployed on Reactive Lasna. It subscribes to `ProofSubmitted`
///         events of the ProofRegistry on the execution chain (Base Sepolia).
///         When an agent anchors a proof, the system contract delivers the
///         log to `react()`, which requests a callback to the TaskEscrow on
///         the origin chain (Ethereum Sepolia) instructing it to release the
///         bounty to the agent.
///
///         This contract is the entire "backend" of the protocol: no server,
///         no keeper bot, no bridge relayer watches anything. The network
///         itself delivers the event and posts the callback.
///
///         Authentication: `react()` is guarded by `onlySystem` — only the
///         Reactive system contract (0x8888…8888) can deliver a log record.
///         That check is the Omni successor of the legacy `vmOnly` guard:
///         without it, anyone could hand the contract a fabricated log and
///         trigger payouts.
///
///         Funding: reactive transactions are billed to this contract in
///         lREACT. Keep reserves credited via the system contract's
///         `depositTo()` (see README); a contract in debt goes silent.
contract AgentBountyReactive is AbstractReactive {
    /// @notice topic0 of ProofRegistry.ProofSubmitted(uint256,address,bytes32,string).
    uint256 public constant PROOF_SUBMITTED_TOPIC_0 =
        uint256(keccak256("ProofSubmitted(uint256,address,bytes32,string)"));

    /// @notice Gas limit requested for the release callback. The network
    ///         minimum is 100_000; the proxy withholds its accounting and
    ///         payment-settlement gas from this budget before forwarding.
    uint64 public constant CALLBACK_GAS_LIMIT = 1_000_000;

    /// @notice Chain the proofs are anchored on (Base Sepolia: 84532).
    uint256 public immutable executionChainId;

    /// @notice ProofRegistry contract on the execution chain.
    address public immutable proofRegistry;

    /// @notice Chain the escrow lives on (Ethereum Sepolia: 11155111).
    uint256 public immutable originChainId;

    /// @notice TaskEscrow on the origin chain — the callback recipient.
    /// @dev Set once after the escrow is deployed (the escrow needs this
    ///      contract's address immutably at its own construction, so the
    ///      cycle is broken on this side, per the documented deploy order).
    address public escrow;

    /// @notice Deployer / administrator of this controller.
    address public immutable owner;

    /// @notice How many proofs have been accepted and turned into callbacks.
    uint256 public reactions;

    event EscrowSet(address indexed escrow);
    event ProofAccepted(uint256 indexed taskId, address indexed agent, bytes32 proofHash);
    event CallbackRequested(uint256 indexed taskId, address indexed escrow);

    error NotOwner();
    error ZeroAddress();

    /// @param executionChainId_ Chain ID of the ProofRegistry (84532).
    /// @param proofRegistry_    ProofRegistry address on that chain.
    /// @param originChainId_    Chain ID of the TaskEscrow (11155111).
    constructor(uint256 executionChainId_, address proofRegistry_, uint256 originChainId_) payable {
        if (proofRegistry_ == address(0)) revert ZeroAddress();
        executionChainId = executionChainId_;
        proofRegistry = proofRegistry_;
        originChainId = originChainId_;
        owner = msg.sender;

        SYSTEM.subscribe(
            executionChainId_,
            proofRegistry_,
            PROOF_SUBMITTED_TOPIC_0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    /// @notice Point the controller at the deployed TaskEscrow. Owner only.
    function setEscrow(address escrow_) external {
        if (msg.sender != owner) revert NotOwner();
        if (escrow_ == address(0)) revert ZeroAddress();
        escrow = escrow_;
        emit EscrowSet(escrow_);
    }

    /// @inheritdoc IReactive
    /// @dev Non-matching logs fall through silently: reverting here would
    ///      still bill this contract for the burned gas (documented system
    ///      behaviour), so filtering is done with early returns instead.
    function react(LogRecord memory log_) external override onlySystem {
        if (log_.chainId != executionChainId) return;
        if (log_.contractAddress != proofRegistry) return;
        if (log_.topic0 != PROOF_SUBMITTED_TOPIC_0) return;
        if (escrow == address(0)) return;

        // ProofSubmitted(uint256 indexed taskId, address indexed agent,
        // bytes32 proofHash, string evidenceURI): taskId and agent ride in
        // topics 1 and 2; the data payload is abi.encode(proofHash, uri).
        uint256 taskId = log_.topic1;
        address agent = address(uint160(log_.topic2));
        (bytes32 proofHash,) = abi.decode(log_.data, (bytes32, string));

        // The first payload argument is a placeholder: the network
        // overwrites its 160 bits with this contract's address, and the
        // escrow verifies it via onlyCallbackSender.
        bytes memory payload = abi.encodeWithSignature(
            "release(address,uint256,bytes32,address)", address(0), taskId, proofHash, agent
        );

        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: originChainId,
                recipient: escrow,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );

        reactions++;
        emit ProofAccepted(taskId, agent, proofHash);
        emit CallbackRequested(taskId, escrow);
    }

    /// @notice Settles outstanding system-contract debt from this contract's
    ///         own balance. Anyone may call it.
    function coverDebt() external {
        _coverDebt();
    }
}
