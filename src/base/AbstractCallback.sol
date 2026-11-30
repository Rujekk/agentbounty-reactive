// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "../interfaces/IPayable.sol";
import { AbstractPayer } from "./AbstractPayer.sol";

/// @title AbstractCallback — base contract for destination-chain contracts that
///         receive Reactive Network callbacks.
/// @notice Minimal local implementation of the documented reactive-lib-omni
///         surface. Two independent checks authenticate every callback, and
///         both are required:
///         1. `onlyServiceProvider` (from AbstractPayer): the caller is the
///            chain's callback proxy — without it, anyone could call the
///            method directly and pass an arbitrary first argument.
///         2. `onlyCallbackSender(reactive_)`: the address the network
///            injected into the first payload slot is the reactive contract
///            authorized at construction — without it, any reactive contract
///            could drive this contract through the legitimate proxy.
///         This pair is the Omni successor of the legacy `rvmIdOnly` check.
///         Both the proxy and the authorized sender are immutable: a wrong
///         address at deployment means redeploying.
abstract contract AbstractCallback is AbstractPayer {
    /// @notice The injected sender is not the authorized reactive contract.
    error CallbackNotAuthorized(address expected_, address actual_);

    /// @notice The reactive contract authorized to trigger this contract's
    ///         callbacks. Immutable by design.
    address public immutable _CALLBACK_SENDER;

    /// @param callbackProxy_  The callback proxy on this chain (service provider).
    /// @param callbackSender_ The reactive contract on Reactive Network whose
    ///                        callbacks this contract accepts.
    constructor(IPayable callbackProxy_, address callbackSender_) AbstractPayer(callbackProxy_) {
        _CALLBACK_SENDER = callbackSender_;
    }

    /// @notice Rejects callbacks whose injected sender is not the authorized
    ///         reactive contract. The first argument of every callback method
    ///         must be passed here.
    modifier onlyCallbackSender(address reactive_) {
        if (reactive_ != _CALLBACK_SENDER) {
            revert CallbackNotAuthorized(_CALLBACK_SENDER, reactive_);
        }
        _;
    }
}
