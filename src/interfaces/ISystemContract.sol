// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title ISystemContract — Reactive Network (Omni) system contract interface.
/// @notice Minimal local declaration of the interface surface documented at
///         dev.reactive.network (Reactive Contracts / Economy), implemented by
///         the system contract at 0x8888888888888888888888888888888888888888 on
///         both Reactive Mainnet (1597) and Lasna Testnet (5318007).
interface ISystemContract {
    enum CallbackVersion {
        V_1_0
    }

    /// @notice Configuration for a V_1_0 callback request.
    /// @param chainId   Destination chain ID.
    /// @param recipient Target contract on the destination chain.
    /// @param gasLimit  Execution gas limit for the callback (min 100_000).
    /// @param payload   ABI-encoded call; its first 160 bits are overwritten by
    ///                  the network with the requesting reactive contract's
    ///                  address, so it must start with an `address` argument
    ///                  (pass address(0) as a placeholder).
    struct CallbackConfiguration_V_1_0 {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    function subscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external;

    function unsubscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external;

    function requestCallback(CallbackVersion version_, bytes memory config_) external;

    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 memory config_) external;

    /// @notice Credits `contract_` with reserves (settles its debt first).
    function depositTo(address contract_) external payable;

    /// @notice Outstanding fee debt of `contract_`.
    function debt(address contract_) external view returns (uint256);

    /// @notice Pre-paid fee reserves of `contract_`.
    function reserves(address contract_) external view returns (uint256);
}
