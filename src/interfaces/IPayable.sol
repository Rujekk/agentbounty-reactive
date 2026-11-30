// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title IPayable — the fee-accounting surface of a Reactive service provider
///         (the system contract on Reactive chains, or a callback proxy on a
///         destination chain). Both expose identical accounting: balances are
///         the contract's own, reserves are pre-paid credit held here, and
///         debt blocks execution while it is greater than zero.
interface IPayable {
    /// @notice Credits `contract_` with reserves (settles its debt first).
    function depositTo(address contract_) external payable;

    /// @notice Outstanding fee debt of `contract_`.
    function debt(address contract_) external view returns (uint256);

    /// @notice Pre-paid fee reserves of `contract_`.
    function reserves(address contract_) external view returns (uint256);
}
