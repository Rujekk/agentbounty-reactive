// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title ProofRegistry — execution-chain anchor for AI-agent work proofs.
/// @notice Deployed on the execution chain (Base Sepolia in the reference
///         deployment). An autonomous agent that completed a bounty task
///         anchors the hash of its deliverable here. The `ProofSubmitted`
///         event is what the reactive contract on Reactive Lasna subscribes
///         to; the emission of this event is the single trigger that moves
///         money — no bot, keeper, or bridge relayer is involved afterwards.
///
///         In the Option A topology the Reactive callback lands back on the
///         origin chain (the escrow), so this contract deliberately does not
///         inherit AbstractCallback: it receives no callbacks. Its job is to
///         be a tamper-evident, single-shot proof log.
///
///         One proof per task: the first submission wins and can never be
///         overwritten, so an agent cannot quietly swap its deliverable
///         after the fact, and a third party cannot front-run a release with
///         a proof of its own — the escrow additionally checks that the
///         submitting agent equals the agent the task was assigned to.
contract ProofRegistry {
    /// @notice Emitted once per task when its agent anchors a proof.
    /// @param taskId    ID of the task in the origin-chain TaskEscrow.
    /// @param agent     The submitting agent (msg.sender — cannot be spoofed).
    /// @param proofHash Hash of the deliverable (e.g. keccak256 of the work
    ///                  product, or of an IPFS CID string).
    /// @param evidenceURI Pointer to the deliverable itself (ipfs://, https://).
    event ProofSubmitted(uint256 indexed taskId, address indexed agent, bytes32 proofHash, string evidenceURI);

    struct Proof {
        address agent;
        bytes32 proofHash;
        string evidenceURI;
        uint256 submittedAt;
    }

    /// @notice taskId => the anchored proof (zero-valued until submitted).
    mapping(uint256 => Proof) public proofs;

    /// @notice taskId => whether a proof has been anchored.
    mapping(uint256 => bool) public hasProof;

    error ProofAlreadySubmitted(uint256 taskId);
    error EmptyProof();

    /// @notice Anchor the proof of completion for `taskId`.
    /// @dev The agent identity is taken from msg.sender, never from a
    ///      parameter, so a proof cannot be attributed to someone else.
    function submitProof(uint256 taskId, bytes32 proofHash, string calldata evidenceURI) external {
        if (hasProof[taskId]) {
            revert ProofAlreadySubmitted(taskId);
        }
        if (proofHash == bytes32(0)) {
            revert EmptyProof();
        }
        hasProof[taskId] = true;
        proofs[taskId] = Proof({
            agent: msg.sender,
            proofHash: proofHash,
            evidenceURI: evidenceURI,
            submittedAt: block.timestamp
        });
        emit ProofSubmitted(taskId, msg.sender, proofHash, evidenceURI);
    }
}
