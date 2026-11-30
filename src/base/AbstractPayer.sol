// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "../interfaces/IPayable.sol";

/// @title AbstractPayer — fee-payment base for reactive and callback contracts.
/// @notice Minimal local implementation of the behaviour documented for the
///         reactive-lib-omni `AbstractPayer` (dev.reactive.network, "Economy"
///         and "Callback Contracts"): the service provider (system contract or
///         callback proxy) bills the contract for execution; charges consume
///         reserves first, and any shortfall is collected by calling `pay()`
///         on the contract inside the same transaction. A contract in debt
///         receives no further executions until the debt is settled.
abstract contract AbstractPayer {
    /// @notice The caller is not the authorized service provider.
    error NotAuthorized(address sender_, address provider_);

    /// @notice The contract balance cannot cover the requested payment.
    error InsufficientFunds(uint256 required_, uint256 available_);

    /// @notice The payment transfer to the service provider failed.
    error TransferFailed();

    /// @notice The only contract allowed to bill this contract: the system
    ///         contract for reactive contracts, the callback proxy for
    ///         callback contracts. Immutable by design.
    IPayable public immutable _SERVICE_PROVIDER;

    constructor(IPayable serviceProvider_) {
        _SERVICE_PROVIDER = serviceProvider_;
    }

    /// @notice Accepts native-token funding at any time.
    receive() external payable virtual {}

    /// @notice Rejects calls from anyone but the service provider.
    modifier onlyServiceProvider() {
        _onlyServiceProvider();
        _;
    }

    function _onlyServiceProvider() internal view {
        if (msg.sender != address(_SERVICE_PROVIDER)) {
            revert NotAuthorized(msg.sender, address(_SERVICE_PROVIDER));
        }
    }

    /// @notice Pays `amount_` to the service provider. Only the provider can
    ///         call this; it is how the provider collects outstanding charges
    ///         from the contract's own balance.
    function pay(uint256 amount_) external onlyServiceProvider {
        _pay(payable(address(_SERVICE_PROVIDER)), amount_);
    }

    /// @notice Settles the outstanding debt to the service provider from this
    ///         contract's balance. Internal: expose it (e.g. as `coverDebt()`)
    ///         if outside callers should be able to revive the contract.
    function _coverDebt() internal {
        uint256 amount = _SERVICE_PROVIDER.debt(address(this));
        _pay(payable(address(_SERVICE_PROVIDER)), amount);
    }

    function _pay(address payable recipient_, uint256 amount_) internal {
        if (address(this).balance < amount_) {
            revert InsufficientFunds(amount_, address(this).balance);
        }
        if (amount_ > 0) {
            (bool success,) = recipient_.call{ value: amount_ }("");
            if (!success) {
                revert TransferFailed();
            }
        }
    }
}
