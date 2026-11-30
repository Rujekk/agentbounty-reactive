// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "../src/interfaces/ISystemContract.sol";
import { IReactive } from "../src/interfaces/IReactive.sol";
import { IPayable } from "../src/interfaces/IPayable.sol";
import { AbstractPayer } from "../src/base/AbstractPayer.sol";
import { AgentBountyReactive } from "../src/ReactiveController.sol";
import { TaskEscrow } from "../src/OriginContract.sol";
import { ProofRegistry } from "../src/DestinationExecutor.sol";

/// @notice Minimal cheatcode surface used by this suite (avoids a forge-std
///         dependency so the repo builds with zero external packages).
interface Vm {
    function prank(address msgSender) external;
    function deal(address account, uint256 newBalance) external;
    function warp(uint256 newTimestamp) external;
    function etch(address target, bytes calldata newRuntimeBytecode) external;
}

/// @notice Stand-in for the Reactive system contract. An instance's code is
///         etched onto the real system address (0x8888…8888) so the reactive
///         controller under test talks to it exactly as it would on Lasna.
///         Records subscriptions and callback requests for assertions.
contract MockSystemContract {
    uint256 public subscribeCount;
    uint256 public lastSubChainId;
    address public lastSubContract;
    uint256 public lastSubTopic0;

    uint256 public callbackCount;
    uint256 public lastCallbackChainId;
    address public lastCallbackRecipient;
    uint64 public lastCallbackGasLimit;
    bytes public lastCallbackPayload;

    mapping(address => uint256) public reservesOf;
    mapping(address => uint256) public debtOf;

    function subscribe(uint256 chainId_, address contract_, uint256 topic0_, uint256, uint256, uint256) external {
        subscribeCount++;
        lastSubChainId = chainId_;
        lastSubContract = contract_;
        lastSubTopic0 = topic0_;
    }

    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external {}

    function requestCallback(ISystemContract.CallbackVersion, bytes memory) external {}

    function requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0 memory config_) external {
        callbackCount++;
        lastCallbackChainId = config_.chainId;
        lastCallbackRecipient = config_.recipient;
        lastCallbackGasLimit = config_.gasLimit;
        lastCallbackPayload = config_.payload;
    }

    function depositTo(address contract_) external payable {
        reservesOf[contract_] += msg.value;
    }

    function debt(address contract_) external view returns (uint256) {
        return debtOf[contract_];
    }

    function reserves(address contract_) external view returns (uint256) {
        return reservesOf[contract_];
    }

    function setDebt(address contract_, uint256 amount_) external {
        debtOf[contract_] = amount_;
    }

    receive() external payable {}
}

/// @notice Stand-in for a destination-chain callback proxy (fee accounting
///         only; delivery itself is simulated by pranked calls in the tests).
contract MockCallbackProxy {
    mapping(address => uint256) public debtOf;
    mapping(address => uint256) public reservesOf;

    function depositTo(address contract_) external payable {
        reservesOf[contract_] += msg.value;
    }

    function debt(address contract_) external view returns (uint256) {
        return debtOf[contract_];
    }

    function reserves(address contract_) external view returns (uint256) {
        return reservesOf[contract_];
    }

    function setDebt(address contract_, uint256 amount_) external {
        debtOf[contract_] = amount_;
    }

    receive() external payable {}
}

contract ReactiveEndToEndTest {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    address payable internal constant SYSTEM_ADDR = payable(0x8888888888888888888888888888888888888888);
    uint256 internal constant PROOF_TOPIC0 = uint256(keccak256("ProofSubmitted(uint256,address,bytes32,string)"));
    uint256 internal constant EXEC_CHAIN = 84532; // Base Sepolia
    uint256 internal constant ORIGIN_CHAIN = 11155111; // Ethereum Sepolia

    address internal constant POSTER = address(0x1001);
    address internal constant AGENT = address(0x1002);
    address internal constant STRANGER = address(0x1003);

    bytes32 internal constant SPEC_HASH = keccak256("task-spec: summarize the repo");
    bytes32 internal constant PROOF_HASH = keccak256("agent-deliverable-v1");
    uint256 internal constant BOUNTY = 0.05 ether;

    MockSystemContract internal system;
    MockCallbackProxy internal proxy;
    ProofRegistry internal registry;
    AgentBountyReactive internal rsc;
    TaskEscrow internal escrow;

    // ---------- assertions (forge-std free) ----------

    function assertTrue(bool cond, string memory msg_) internal pure {
        if (!cond) revert(msg_);
    }

    function assertEq(uint256 a, uint256 b, string memory msg_) internal pure {
        if (a != b) revert(msg_);
    }

    function assertEq(address a, address b, string memory msg_) internal pure {
        if (a != b) revert(msg_);
    }

    function assertEq(bytes32 a, bytes32 b, string memory msg_) internal pure {
        if (a != b) revert(msg_);
    }

    function _fails(address target, bytes memory data) internal returns (bool) {
        (bool ok,) = target.call(data);
        return !ok;
    }

    // ---------- fixture ----------

    function setUp() public {
        vm.deal(address(this), 100 ether);
        vm.deal(POSTER, 10 ether);
        vm.deal(AGENT, 1 ether);
        vm.deal(STRANGER, 1 ether);

        // The reactive controller hardcodes the system contract address, so
        // place the mock's code there before deploying anything that calls it.
        MockSystemContract mockImpl = new MockSystemContract();
        vm.etch(SYSTEM_ADDR, address(mockImpl).code);
        system = MockSystemContract(SYSTEM_ADDR);

        registry = new ProofRegistry();
        rsc = new AgentBountyReactive(EXEC_CHAIN, address(registry), ORIGIN_CHAIN);
        proxy = new MockCallbackProxy();
        escrow = new TaskEscrow(IPayable(address(proxy)), address(rsc));
        rsc.setEscrow(address(escrow));
    }

    function _deadline() internal view returns (uint256) {
        return block.timestamp + 1 days;
    }

    function _postTask() internal returns (uint256 taskId) {
        vm.prank(POSTER);
        taskId = escrow.postTask{ value: BOUNTY }(AGENT, SPEC_HASH, _deadline());
    }

    function _proofLog(uint256 taskId, address agent, bytes32 proofHash)
        internal
        view
        returns (IReactive.LogRecord memory)
    {
        return IReactive.LogRecord({
            chainId: EXEC_CHAIN,
            contractAddress: address(registry),
            topic0: PROOF_TOPIC0,
            topic1: taskId,
            topic2: uint256(uint160(agent)),
            topic3: 0,
            data: abi.encode(proofHash, "ipfs://deliverable"),
            blockNumber: block.number,
            opCode: 3,
            blockHash: 0,
            txHash: 0,
            logIndex: 0
        });
    }

    // ---------- deployment & subscription ----------

    function testDeploymentSubscribesToProofs() public view {
        assertEq(system.subscribeCount(), 1, "exactly one subscription");
        assertEq(system.lastSubChainId(), EXEC_CHAIN, "subscribed chain");
        assertEq(system.lastSubContract(), address(registry), "subscribed contract");
        assertEq(system.lastSubTopic0(), PROOF_TOPIC0, "subscribed topic0");
        assertEq(rsc.PROOF_SUBMITTED_TOPIC_0(), PROOF_TOPIC0, "controller topic0 constant matches the event signature");
        assertEq(rsc.escrow(), address(escrow), "escrow wired");
        assertEq(escrow._CALLBACK_SENDER(), address(rsc), "escrow authorizes the RSC");
    }

    // ---------- escrow: posting ----------

    function testPostTaskLocksBounty() public {
        uint256 taskId = _postTask();
        assertEq(taskId, 1, "first task id");
        assertEq(address(escrow).balance, BOUNTY, "bounty locked in escrow");
        (address poster, address agent, uint256 amount, bytes32 specHash, uint256 deadline, bool released, bool refunded,) =
            escrow.tasks(taskId);
        assertEq(poster, POSTER, "poster stored");
        assertEq(agent, AGENT, "agent stored");
        assertEq(amount, BOUNTY, "amount stored");
        assertEq(specHash, SPEC_HASH, "spec hash stored");
        assertEq(deadline, _deadline(), "deadline stored");
        assertTrue(!released && !refunded, "task open");
    }

    function testPostTaskRejectsZeroBounty() public {
        bytes memory data = abi.encodeCall(TaskEscrow.postTask, (AGENT, SPEC_HASH, _deadline()));
        vm.prank(POSTER);
        assertTrue(_fails(address(escrow), data), "zero bounty must revert");
    }

    function testPostTaskRejectsPastDeadline() public {
        vm.prank(POSTER);
        bytes memory data = abi.encodeCall(TaskEscrow.postTask, (AGENT, SPEC_HASH, block.timestamp));
        (bool ok,) = address(escrow).call{ value: BOUNTY }(data);
        assertTrue(!ok, "past deadline must revert");
    }

    // ---------- proof registry ----------

    function testSubmitProofAnchorsProof() public {
        vm.prank(AGENT);
        registry.submitProof(1, PROOF_HASH, "ipfs://deliverable");
        assertTrue(registry.hasProof(1), "proof recorded");
        (address agent, bytes32 proofHash,, uint256 submittedAt) = registry.proofs(1);
        assertEq(agent, AGENT, "agent is the submitter");
        assertEq(proofHash, PROOF_HASH, "proof hash stored");
        assertEq(submittedAt, block.timestamp, "timestamp stored");
    }

    function testSubmitProofTwiceReverts() public {
        vm.prank(AGENT);
        registry.submitProof(1, PROOF_HASH, "ipfs://deliverable");
        bytes memory data = abi.encodeCall(ProofRegistry.submitProof, (1, PROOF_HASH, "ipfs://other"));
        vm.prank(STRANGER);
        assertTrue(_fails(address(registry), data), "second proof must revert");
    }

    function testSubmitProofRejectsEmptyHash() public {
        bytes memory data = abi.encodeCall(ProofRegistry.submitProof, (1, bytes32(0), "ipfs://x"));
        vm.prank(AGENT);
        assertTrue(_fails(address(registry), data), "empty proof hash must revert");
    }

    // ---------- reactive controller ----------

    function testReactRequestsReleaseCallback() public {
        _postTask();
        IReactive.LogRecord memory log_ = _proofLog(1, AGENT, PROOF_HASH);

        vm.prank(SYSTEM_ADDR);
        rsc.react(log_);

        assertEq(system.callbackCount(), 1, "one callback requested");
        assertEq(system.lastCallbackChainId(), ORIGIN_CHAIN, "callback goes to origin chain");
        assertEq(system.lastCallbackRecipient(), address(escrow), "callback recipient is the escrow");
        assertEq(uint256(system.lastCallbackGasLimit()), 1_000_000, "callback gas limit");
        assertEq(rsc.reactions(), 1, "reaction counted");

        bytes memory payload = system.lastCallbackPayload();
        bytes4 selector;
        address placeholder;
        uint256 taskId;
        bytes32 proofHash;
        address agent;
        assembly {
            selector := mload(add(payload, 0x20))
        }
        (placeholder, taskId, proofHash, agent) =
            abi.decode(_slice(payload, 4), (address, uint256, bytes32, address));
        assertTrue(selector == TaskEscrow.release.selector, "payload calls release()");
        assertEq(placeholder, address(0), "first arg is the address(0) placeholder");
        assertEq(taskId, 1, "payload task id");
        assertEq(proofHash, PROOF_HASH, "payload proof hash");
        assertEq(agent, AGENT, "payload agent");
    }

    function testReactRejectsNonSystemCaller() public {
        IReactive.LogRecord memory log_ = _proofLog(1, AGENT, PROOF_HASH);
        bytes memory data = abi.encodeCall(IReactive.react, (log_));
        vm.prank(STRANGER);
        assertTrue(_fails(address(rsc), data), "react() from a stranger must revert");
        assertEq(system.callbackCount(), 0, "no callback requested");
    }

    function testReactIgnoresForeignChainLog() public {
        IReactive.LogRecord memory log_ = _proofLog(1, AGENT, PROOF_HASH);
        log_.chainId = 1; // not the execution chain
        vm.prank(SYSTEM_ADDR);
        rsc.react(log_); // must NOT revert (reverting still bills the contract)
        assertEq(system.callbackCount(), 0, "foreign log ignored");
    }

    function testReactIgnoresWrongContractLog() public {
        IReactive.LogRecord memory log_ = _proofLog(1, AGENT, PROOF_HASH);
        log_.contractAddress = STRANGER; // not the ProofRegistry
        vm.prank(SYSTEM_ADDR);
        rsc.react(log_);
        assertEq(system.callbackCount(), 0, "wrong-contract log ignored");
    }

    function testReactIgnoresWrongTopicLog() public {
        IReactive.LogRecord memory log_ = _proofLog(1, AGENT, PROOF_HASH);
        log_.topic0 = uint256(keccak256("Transfer(address,address,uint256)"));
        vm.prank(SYSTEM_ADDR);
        rsc.react(log_);
        assertEq(system.callbackCount(), 0, "wrong-topic log ignored");
    }

    // ---------- end-to-end (local simulation of the live loop) ----------

    function testEndToEndRelease() public {
        uint256 taskId = _postTask();

        vm.prank(AGENT);
        registry.submitProof(taskId, PROOF_HASH, "ipfs://deliverable");

        vm.prank(SYSTEM_ADDR);
        rsc.react(_proofLog(taskId, AGENT, PROOF_HASH));
        assertEq(system.callbackCount(), 1, "callback requested");

        uint256 agentBefore = AGENT.balance;
        // Simulate the Sepolia callback proxy delivering the callback: the
        // caller is the proxy, and the network has overwritten the payload's
        // first argument with the reactive contract's address.
        vm.prank(address(proxy));
        escrow.release(address(rsc), taskId, PROOF_HASH, AGENT);

        assertEq(AGENT.balance, agentBefore + BOUNTY, "agent paid in full");
        assertEq(address(escrow).balance, 0, "escrow drained for the task");
        (,, uint256 amount,,, bool released,, bytes32 storedProof) = escrow.tasks(taskId);
        assertEq(amount, 0, "amount zeroed");
        assertTrue(released, "task marked released");
        assertEq(storedProof, PROOF_HASH, "proof hash recorded on the task");
    }

    // ---------- escrow: release guards ----------

    function testReleaseRejectsWrongCallbackSender() public {
        uint256 taskId = _postTask();
        bytes memory data = abi.encodeCall(TaskEscrow.release, (STRANGER, taskId, PROOF_HASH, AGENT));
        vm.prank(address(proxy));
        assertTrue(_fails(address(escrow), data), "release from an unauthorized RSC must revert");
    }

    function testReleaseRejectsDirectCaller() public {
        uint256 taskId = _postTask();
        bytes memory data = abi.encodeCall(TaskEscrow.release, (address(rsc), taskId, PROOF_HASH, AGENT));
        vm.prank(STRANGER);
        assertTrue(_fails(address(escrow), data), "release not via the proxy must revert");
    }

    function testReleaseRejectsWrongAgent() public {
        uint256 taskId = _postTask();
        bytes memory data = abi.encodeCall(TaskEscrow.release, (address(rsc), taskId, PROOF_HASH, STRANGER));
        vm.prank(address(proxy));
        assertTrue(_fails(address(escrow), data), "release to a non-assigned agent must revert");
        (,, uint256 amount,,, bool released,,) = escrow.tasks(taskId);
        assertEq(amount, BOUNTY, "bounty still locked");
        assertTrue(!released, "task still open");
    }

    function testReleaseTwiceReverts() public {
        uint256 taskId = _postTask();
        vm.prank(address(proxy));
        escrow.release(address(rsc), taskId, PROOF_HASH, AGENT);
        bytes memory data = abi.encodeCall(TaskEscrow.release, (address(rsc), taskId, PROOF_HASH, AGENT));
        vm.prank(address(proxy));
        assertTrue(_fails(address(escrow), data), "second release must revert (double-release protection)");
    }

    function testReleaseUnknownTaskReverts() public {
        bytes memory data = abi.encodeCall(TaskEscrow.release, (address(rsc), 999, PROOF_HASH, AGENT));
        vm.prank(address(proxy));
        assertTrue(_fails(address(escrow), data), "release of unknown task must revert");
    }

    // ---------- escrow: refund path ----------

    function testRefundAfterDeadline() public {
        uint256 taskId = _postTask();
        uint256 posterBefore = POSTER.balance;
        vm.warp(_deadline() + 1);
        vm.prank(POSTER);
        escrow.refund(taskId);
        assertEq(POSTER.balance, posterBefore + BOUNTY, "poster refunded in full");
        // A late proof can no longer release a refunded task.
        bytes memory data = abi.encodeCall(TaskEscrow.release, (address(rsc), taskId, PROOF_HASH, AGENT));
        vm.prank(address(proxy));
        assertTrue(_fails(address(escrow), data), "release after refund must revert");
    }

    function testRefundBeforeDeadlineReverts() public {
        uint256 taskId = _postTask();
        bytes memory data = abi.encodeCall(TaskEscrow.refund, (taskId));
        vm.prank(POSTER);
        assertTrue(_fails(address(escrow), data), "early refund must revert");
    }

    function testRefundByStrangerReverts() public {
        uint256 taskId = _postTask();
        vm.warp(_deadline() + 1);
        bytes memory data = abi.encodeCall(TaskEscrow.refund, (taskId));
        vm.prank(STRANGER);
        assertTrue(_fails(address(escrow), data), "refund by non-poster must revert");
    }

    // ---------- payer behaviour (fee plumbing) ----------

    function testPayOnlyByProvider() public {
        vm.deal(address(escrow), 1 ether);
        uint256 proxyBefore = address(proxy).balance;
        vm.prank(address(proxy));
        escrow.pay(0.25 ether);
        assertEq(address(proxy).balance, proxyBefore + 0.25 ether, "provider collected payment");

        bytes memory data = abi.encodeCall(AbstractPayer.pay, (0.1 ether));
        vm.prank(STRANGER);
        assertTrue(_fails(address(escrow), data), "pay() from a stranger must revert");
    }

    function testCoverDebtSettlesWithProxy() public {
        vm.deal(address(escrow), 1 ether);
        proxy.setDebt(address(escrow), 0.1 ether);
        uint256 proxyBefore = address(proxy).balance;
        escrow.coverDebt(); // callable by anyone (here: the test contract)
        assertEq(address(proxy).balance, proxyBefore + 0.1 ether, "debt settled from escrow balance");
    }

    function testControllerPayOnlyBySystem() public {
        vm.deal(address(rsc), 1 ether);
        uint256 systemBefore = SYSTEM_ADDR.balance;
        vm.prank(SYSTEM_ADDR);
        rsc.pay(0.2 ether);
        assertEq(SYSTEM_ADDR.balance, systemBefore + 0.2 ether, "system collected payment");

        bytes memory data = abi.encodeCall(AbstractPayer.pay, (0.1 ether));
        vm.prank(STRANGER);
        assertTrue(_fails(address(rsc), data), "controller pay() from a stranger must revert");
    }

    // ---------- helpers ----------

    function _slice(bytes memory data, uint256 start) internal pure returns (bytes memory out) {
        out = new bytes(data.length - start);
        for (uint256 i = start; i < data.length; i++) {
            out[i - start] = data[i];
        }
    }
}
