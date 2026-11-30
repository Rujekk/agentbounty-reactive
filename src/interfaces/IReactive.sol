// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title IReactive — interface every Reactive (Omni) reactive contract implements.
/// @notice `LogRecord` is the normalized form of an EVM log delivered by the
///         system contract. `data` holds the ABI-encoded non-indexed event
///         parameters only; `opCode` is the number of topics the original log
///         had (a LOG3 event arrives with opCode == 3); `blockHash` and
///         `txHash` are uint256, not bytes32. Layout per dev.reactive.network.
interface IReactive {
    struct LogRecord {
        uint256 chainId;
        address contractAddress;
        uint256 topic0;
        uint256 topic1;
        uint256 topic2;
        uint256 topic3;
        bytes data;
        uint256 blockNumber;
        uint256 opCode;
        uint256 blockHash;
        uint256 txHash;
        uint256 logIndex;
    }

    /// @notice Called by the system contract when a subscribed log appears.
    function react(LogRecord memory log_) external;
}
