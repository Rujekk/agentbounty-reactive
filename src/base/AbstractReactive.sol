// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "../interfaces/ISystemContract.sol";
import { IReactive } from "../interfaces/IReactive.sol";
import { IPayable } from "../interfaces/IPayable.sol";
import { AbstractPayer } from "./AbstractPayer.sol";

/// @title AbstractReactive — base contract for Reactive (Omni) reactive contracts.
/// @notice Minimal local implementation of the documented reactive-lib-omni
///         surface. In the Omni model there are no RVMs and no dual state:
///         a reactive contract is an ordinary contract on Reactive Network,
///         and reactive transactions are delivered by the system contract.
///         The legacy `vmOnly` guard is therefore replaced by `onlySystem`:
///         `react()` accepts calls from the system contract only, so nobody
///         can feed the contract a fabricated log record.
abstract contract AbstractReactive is AbstractPayer, IReactive {
    /// @notice The Reactive system contract (same address on mainnet & Lasna).
    ISystemContract internal constant SYSTEM = ISystemContract(payable(0x8888888888888888888888888888888888888888));

    /// @notice Wildcard value for any topic position of a subscription.
    uint256 internal constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    constructor() AbstractPayer(IPayable(address(SYSTEM))) {}

    /// @notice Guards methods (above all `react()`) that may only be invoked
    ///         by the system contract delivering a reactive transaction.
    modifier onlySystem() {
        _onlyServiceProvider();
        _;
    }
}
