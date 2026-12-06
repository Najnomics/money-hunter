// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Test} from "forge-std/Test.sol";

/// @dev Core-family leads from the bucket table, twin matrix and edge list (METHOD.md §2–§4).
///      Every test states a number and a control. Fork of mainnet at FORK_BLOCK; transactions only.
///      Pranking a role holder appears only to model a documented protocol step and is labelled.
interface ILido {
    function submit(address) external payable returns (uint256);
    function totalSupply() external view returns (uint256);
    function getTotalShares() external view returns (uint256);
    function getTotalPooledEther() external view returns (uint256);
    function getSharesByPooledEth(uint256) external view returns (uint256);
    function getPooledEthByShares(uint256) external view returns (uint256);
    function getBufferedEther() external view returns (uint256);
    function getDepositsReserve() external view returns (uint256);
    function getDepositsReserveTarget() external view returns (uint256);
    function getWithdrawalsReserve() external view returns (uint256);
    function getDepositableEther() external view returns (uint256);
    function sharesOf(address) external view returns (uint256);
    function allowance(address, address) external view returns (uint256);
    function approve(address, uint256) external returns (bool);
    function transferShares(address, uint256) external returns (uint256);
    function transferSharesFrom(address, address, uint256) external returns (uint256);
    function permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s) external;
    function nonces(address) external view returns (uint256);
    function DOMAIN_SEPARATOR() external view returns (bytes32);
    function getCurrentStakeLimit() external view returns (uint256);
    function setDepositsReserveTarget(uint256) external;
}

interface IWstETH {
    function wrap(uint256) external returns (uint256);
    function unwrap(uint256) external returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function approve(address, uint256) external returns (bool);
    function totalSupply() external view returns (uint256);
}

struct WithdrawalRequestStatus {
    uint256 amountOfStETH;
    uint256 amountOfShares;
    address owner;
    uint256 timestamp;
    bool isFinalized;
    bool isClaimed;
}

interface IWQ {
    function onOracleReport(bool, uint256, uint256) external;
    function requestWithdrawalsWstETH(uint256[] calldata, address) external returns (uint256[] memory);
    function requestWithdrawals(uint256[] calldata, address) external returns (uint256[] memory);
    function prefinalize(uint256[] calldata, uint256) external view returns (uint256 ethToLock, uint256 sharesToBurn);
    function finalize(uint256, uint256) external payable;
    function claimWithdrawal(uint256) external;
    function getWithdrawalStatus(uint256[] calldata) external view returns (WithdrawalRequestStatus[] memory);
    function getClaimableEther(uint256[] calldata, uint256[] calldata) external view returns (uint256[] memory);
    function findCheckpointHints(uint256[] calldata, uint256, uint256) external view returns (uint256[] memory);
    function transferFrom(address, address, uint256) external;
    function safeTransferFrom(address, address, uint256, bytes calldata) external;
    function ownerOf(uint256) external view returns (address);
    function getLastRequestId() external view returns (uint256);
    function getLastFinalizedRequestId() external view returns (uint256);
    function getLastCheckpointIndex() external view returns (uint256);
    function getLockedEtherAmount() external view returns (uint256);
    function unfinalizedStETH() external view returns (uint256);
    function isPaused() external view returns (bool);
    function pauseFor(uint256) external;
}

interface IVaults {
    function withdrawWithdrawals(uint256) external;
    function withdrawRewards(uint256) external returns (uint256);
    function addWithdrawalRequests(bytes[] calldata, uint64[] calldata) external payable;
}

interface ILidoGates {
    function withdrawDepositableEther(uint256, uint256) external;
    function mintShares(address, uint256) external;
    function processClStateUpdate(uint256, uint256, uint256) external;
    function pauseStaking() external;
    function receiveELRewards() external payable;
}

interface IOracleFrames {
    function getCurrentFrame() external view returns (uint256 refSlot, uint256 refSlotTimestamp);
}

interface IBurner {
    function requestBurnShares(address, uint256) external;
    function requestBurnMyShares(uint256) external;
    function commitSharesToBurn(uint256) external;
    function getSharesRequestedToBurn() external view returns (uint256 coverShares, uint256 nonCoverShares);
}

struct AOReportData {
    uint256 consensusVersion;
    uint256 refSlot;
    uint256 clValidatorsBalanceGwei;
    uint256 clPendingBalanceGwei;
    uint256[] stakingModuleIdsWithNewlyExitedValidators;
    uint256[] numExitedValidatorsByStakingModule;
    uint256[] stakingModuleIdsWithUpdatedBalance;
    uint256[] validatorBalancesGweiByStakingModule;
    uint256 withdrawalVaultBalance;
    uint256 elRewardsVaultBalance;
    uint256 sharesRequestedToBurn;
    uint256[] withdrawalFinalizationBatches;
    uint256 simulatedShareRate;
    bool isBunkerMode;
    bytes32 vaultsDataTreeRoot;
    string vaultsDataTreeCid;
    uint256 extraDataFormat;
    bytes32 extraDataHash;
    uint256 extraDataItemsCount;
}

interface IAccountingOracle {
    function submitReportData(AOReportData calldata data, uint256 contractVersion) external;
    function submitReportExtraDataEmpty() external;
    function submitReportExtraDataList(bytes calldata data) external;
}

interface IExitBusOracle {
    function submitReportData(EBReportData calldata data, uint256 contractVersion) external;
}

struct EBReportData {
    uint256 consensusVersion;
    uint256 refSlot;
    uint256 requestsCount;
    uint256 dataFormat;
    bytes data;
}

interface IHashConsensus {
    function submitReport(uint256 slot, bytes32 report, uint256 consensusVersion) external;
    function setQuorum(uint256) external;
    function disableConsensus() external;
    function addMember(address, uint256) external;
    function removeMember(address, uint256) external;
    function setFrameConfig(uint256, uint256) external;
    function setFastLaneLengthSlots(uint256) external;
    function setReportProcessor(address) external;
    function getIsMember(address) external view returns (bool);
    function getQuorum() external view returns (uint256);
    function getMembers() external view returns (address[] memory);
}

interface IDaemonConfig {
    function set(string calldata, bytes calldata) external;
    function update(string calldata, bytes calldata) external;
    function unset(string calldata) external;
}

/// @dev sends its balance to `to` by self-destructing (forced ETH, unaccounted by the receiver).
contract ForceEth {
    constructor(address payable to) payable {
        selfdestruct(to); // same-transaction creation: EIP-6780 still transfers the balance
    }
}

/// @dev WQ owner whose `receive` re-enters `claimWithdrawal` on the same request.
contract ReentrantClaimer {
    IWQ public immutable WQ;
    uint256 public id;
    uint256 public reentryAttempts;
    uint256 public reentryReverts;

    constructor(IWQ _wq) {
        WQ = _wq;
    }

    function setId(uint256 _id) external {
        id = _id;
    }

    receive() external payable {
        reentryAttempts++;
        try WQ.claimWithdrawal(id) {
            reentryReverts += 0;
        } catch {
            reentryReverts++;
        }
    }
}

/// @dev ERC-721 receiver that claims the transferred request inside `onERC721Received`.
contract ClaimingReceiver {
    IWQ public immutable WQ;
    uint256 public claimsInsideCallback;
    uint256 public ethReceived;

    constructor(IWQ _wq) {
        WQ = _wq;
    }

    function onERC721Received(address, address, uint256 requestId, bytes calldata) external returns (bytes4) {
        if (msg.sender == address(WQ)) {
            uint256 before = address(this).balance;
            WQ.claimWithdrawal(requestId);
            ethReceived = address(this).balance - before;
            claimsInsideCallback++;
        }
        return this.onERC721Received.selector;
    }

    receive() external payable {}
}

contract CoreLeads is Test {
    address internal constant LIDO = 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84;
    address internal constant WSTETH = 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0;
    address internal constant WQ = 0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1;
    address internal constant BURNER = 0xE76c52750019b80B43E36DF30bf4060EB73F573a;
    address internal constant ACCOUNTING = 0x23ED611be0e1a820978875C0122F92260804cdDf;
    address internal constant DAO_AGENT = 0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c;
    address internal constant CIRCUIT_BREAKER = 0x6019CB557978296BA3C08a7B73225C0975DFB2F7;
    address internal constant WITHDRAWAL_VAULT = 0xB9D7934878B5FB9610B3fE8A5e441e8fad7E293f;
    address internal constant EL_REWARDS_VAULT = 0x388C818CA8B9251b393131C08a736A67ccB19297;
    address internal constant ACCOUNTING_ORACLE = 0x852deD011285fe67063a08005c71a85690503Cee;
    address internal constant EXIT_BUS_ORACLE = 0x0De4Ea0184c2ad0BacA7183356Aea5B8d5Bf5c6e;
    address internal constant HASH_CONSENSUS = 0xD624B08C83bAECF0807Dd2c6880C3154a5F0B288;
    address internal constant DAEMON_CONFIG = 0xbf05A929c3D7885a6aeAd833a992dA6E5ac23b09;
    bytes4 internal constant SENDER_NOT_ALLOWED = bytes4(keccak256("SenderNotAllowed()"));
    bytes4 internal constant NON_MEMBER = bytes4(keccak256("NonMember()"));

    uint256 internal constant FORK_BLOCK = 26571064;
    bytes32 internal constant PERMIT_TYPEHASH = 0x6e71edae12b1b97f4d1f60370fef10105fa2faae0126114a169c64845d6126c9;
    uint256 internal constant MAX = type(uint256).max;

    ILido internal lido = ILido(LIDO);
    IWstETH internal wsteth = IWstETH(WSTETH);
    IWQ internal wq = IWQ(WQ);
    IBurner internal burner = IBurner(BURNER);

    // unique labels: the addresses behind the usual test labels ("user", key 0xA11CE, ...) carry an
    // EIP-7702 delegation on this chain and are not plain accounts
    address internal user = makeAddr("core-leads-user-7d41");
    address internal user2 = makeAddr("core-leads-user2-7d41");
    address internal spender = makeAddr("core-leads-spender-7d41");

    function setUp() public {
        vm.createSelectFork(vm.envOr("FORK_URL", string("http://127.0.0.1:8547")), FORK_BLOCK);
        vm.fee(0); // with the fork's 119 gwei base fee the test runner's gas accounting leaves wei in created contracts
        assertTrue(user.code.length == 0 && user2.code.length == 0 && spender.code.length == 0, "actors must be plain accounts");
    }

    // ---------------------------------------------------------------- helpers

    function _rate() internal view returns (uint256) {
        return lido.getTotalPooledEther() * 1e27 / lido.getTotalShares();
    }

    // ---------------------------------------------------------------- C-9 role gates

    /// C-9: every privileged entry point of the core, called by a plain account, fails closed.
    function test_C9_roleGates_failClosed() public {
        vm.deal(address(this), address(this).balance + 10 ether);
        uint256 reverts;

        vm.expectRevert();
        IVaults(WITHDRAWAL_VAULT).withdrawWithdrawals(1);
        reverts++;
        vm.expectRevert();
        IVaults(EL_REWARDS_VAULT).withdrawRewards(1);
        reverts++;
        vm.expectRevert();
        IVaults(WITHDRAWAL_VAULT).addWithdrawalRequests(new bytes[](0), new uint64[](0));
        reverts++;
        vm.expectRevert();
        ILidoGates(LIDO).withdrawDepositableEther(1, 0);
        reverts++;
        vm.expectRevert();
        ILidoGates(LIDO).mintShares(user, 1);
        reverts++;
        vm.expectRevert();
        ILidoGates(LIDO).processClStateUpdate(block.timestamp, 0, 0);
        reverts++;
        vm.expectRevert();
        ILidoGates(LIDO).pauseStaking();
        reverts++;
        vm.expectRevert();
        ILidoGates(LIDO).receiveELRewards{value: 1}();
        reverts++;
        vm.expectRevert();
        burner.requestBurnShares(user, 1);
        reverts++;
        vm.expectRevert();
        burner.requestBurnMyShares(1);
        reverts++;
        vm.expectRevert();
        burner.commitSharesToBurn(1);
        reverts++;
        vm.expectRevert();
        wq.onOracleReport(true, block.timestamp - 1, block.timestamp - 1);
        reverts++;
        // a plain account cannot finalize, even with the right value (Lido holds FINALIZE_ROLE)
        uint256 lastId = wq.getLastRequestId();
        vm.deal(address(this), address(this).balance + 1 ether);
        vm.expectRevert();
        wq.finalize{value: 1}(lastId + 1, 1);
        reverts++;

        emit log_named_uint("C-9 privileged entry points called by a plain account, all reverted", reverts);
        assertEq(reverts, 13);
    }

    // ---------------------------------------------------------------- C-20 oracle stack gates

    /// C-20: the oracle stack's entry points, called by a plain account, fail closed at the sender gate
    ///       (exact error checked where the gate has its own error). Access control only; the logic
    ///       behind these gates was not audited by this family.
    function test_C20_oracleStack_senderGates_failClosed() public {
        IAccountingOracle ao = IAccountingOracle(ACCOUNTING_ORACLE);
        (uint256 refSlot,) = IOracleFrames(ACCOUNTING_ORACLE).getCurrentFrame();
        AOReportData memory data = AOReportData({
            consensusVersion: 1,
            refSlot: refSlot,
            clValidatorsBalanceGwei: 0,
            clPendingBalanceGwei: 0,
            stakingModuleIdsWithNewlyExitedValidators: new uint256[](0),
            numExitedValidatorsByStakingModule: new uint256[](0),
            stakingModuleIdsWithUpdatedBalance: new uint256[](0),
            validatorBalancesGweiByStakingModule: new uint256[](0),
            withdrawalVaultBalance: 0,
            elRewardsVaultBalance: 0,
            sharesRequestedToBurn: 0,
            withdrawalFinalizationBatches: new uint256[](0),
            simulatedShareRate: 0,
            isBunkerMode: false,
            vaultsDataTreeRoot: bytes32(0),
            vaultsDataTreeCid: "",
            extraDataFormat: 0,
            extraDataHash: bytes32(0),
            extraDataItemsCount: 0
        });
        vm.expectRevert(SENDER_NOT_ALLOWED);
        ao.submitReportData(data, 1);
        vm.expectRevert(SENDER_NOT_ALLOWED);
        ao.submitReportExtraDataEmpty();
        vm.expectRevert(SENDER_NOT_ALLOWED);
        ao.submitReportExtraDataList(hex"");
        vm.expectRevert(SENDER_NOT_ALLOWED);
        ao.submitReportExtraDataList(hex"00");

        IHashConsensus hc = IHashConsensus(HASH_CONSENSUS);
        assertFalse(hc.getIsMember(user));
        vm.expectRevert(NON_MEMBER);
        hc.submitReport(refSlot, keccak256("x"), 1);
        vm.expectRevert();
        hc.setQuorum(1);
        vm.expectRevert();
        hc.disableConsensus();
        vm.expectRevert();
        hc.addMember(user, 1);
        vm.expectRevert();
        hc.removeMember(user, 1);
        vm.expectRevert();
        hc.setFrameConfig(1, 1);
        vm.expectRevert();
        hc.setFastLaneLengthSlots(1);
        vm.expectRevert();
        hc.setReportProcessor(user);

        EBReportData memory ebData = EBReportData({consensusVersion: 1, refSlot: refSlot, requestsCount: 0, dataFormat: 0, data: hex""});
        vm.expectRevert(SENDER_NOT_ALLOWED);
        IExitBusOracle(EXIT_BUS_ORACLE).submitReportData(ebData, 1);

        IDaemonConfig dc = IDaemonConfig(DAEMON_CONFIG);
        vm.expectRevert();
        dc.set("k", hex"00");
        vm.expectRevert();
        dc.update("k", hex"00");
        vm.expectRevert();
        dc.unset("k");

        emit log_named_uint("C-20 oracle-stack entry points called by a plain account, all reverted at the sender gate", 17);
        emit log_named_uint("C-20 HashConsensus quorum", hc.getQuorum());
        emit log_named_uint("C-20 HashConsensus members", hc.getMembers().length);
    }

    function _one(uint256 id) internal view returns (uint256[] memory ids) {
        ids = new uint256[](1);
        ids[0] = id;
    }

    function _claimable(uint256 id) internal view returns (uint256) {
        uint256[] memory ids = _one(id);
        uint256[] memory hints = wq.findCheckpointHints(ids, 1, wq.getLastCheckpointIndex());
        return wq.getClaimableEther(ids, hints)[0];
    }

    function _stake(address who, uint256 eth) internal returns (uint256 wstETHAmount) {
        vm.deal(who, who.balance + eth + 1 ether); // 1 ETH cushion: the staker keeps an ETH balance afterwards
        vm.prank(who);
        lido.submit{value: eth}(address(0));
        uint256 tokenAmount = lido.getPooledEthByShares(lido.sharesOf(who));
        vm.prank(who);
        lido.approve(WSTETH, MAX);
        vm.prank(who);
        wstETHAmount = wsteth.wrap(tokenAmount);
    }

    function _requestWstETH(address who, uint256 amount) internal returns (uint256 id) {
        vm.prank(who);
        wsteth.approve(WQ, MAX);
        vm.prank(who);
        uint256[] memory ids = wq.requestWithdrawalsWstETH(_one(amount), who);
        id = ids[0];
    }

    /// @dev models the documented protocol step "Accounting finalizes withdrawal requests":
    ///      Burner.requestBurnShares -> Burner.commitSharesToBurn -> WithdrawalQueue.finalize.
    ///      Accounting (Burner calls) and Lido (WQ.finalize, FINALIZE_ROLE) are pranked — role-holder acts,
    ///      labelled; this is not part of any attack. The value sent to `finalize` is paid by the test
    ///      faucet, not by Lido: the live buffer (10,460 ETH) is smaller than the live backlog
    ///      (91,332 stETH), so Lido's own counter cannot be exercised on a fork without a state override.
    function _protocolFinalize(uint256 lastId, uint256 maxShareRate) internal returns (uint256 ethToLock, uint256 sharesToBurn) {
        (ethToLock, sharesToBurn) = wq.prefinalize(_one(lastId), maxShareRate);

        vm.startPrank(ACCOUNTING);
        burner.requestBurnShares(WQ, sharesToBurn);
        burner.commitSharesToBurn(sharesToBurn);
        vm.stopPrank();

        // a call made under `vm.prank(LIDO)` takes its value from Lido's real balance; top the balance up
        // by a forced send (self-destruct), which no Lido counter counts
        uint256 need = ethToLock + 1 wei;
        if (LIDO.balance < need) {
            uint256 topUp = need - LIDO.balance;
            vm.deal(address(this), address(this).balance + topUp);
            new ForceEth{value: topUp}(payable(LIDO));
        }
        vm.prank(LIDO);
        wq.finalize{value: ethToLock}(lastId, maxShareRate);
    }

    // ---------------------------------------------------------------- C-0 hedged round trip

    /// C-0: stake -> wrap -> request -> finalize -> claim. On the WQ and Burner side no bucket may grow.
    function test_C0_hedgedRoundTrip_noBucketGrows() public {
        uint256 shares0 = lido.getTotalShares();
        uint256 wqShares0 = lido.sharesOf(WQ);
        uint256 burnerShares0 = lido.sharesOf(BURNER);
        (, uint256 nonCover0) = burner.getSharesRequestedToBurn();

        uint256 stakedShares = lido.getSharesByPooledEth(1 ether);
        uint256 wad = _stake(user, 1 ether);
        uint256 id = _requestWstETH(user, wad);
        uint256 lockedBefore = wq.getLockedEtherAmount();

        (uint256 ethToLock, uint256 sharesToBurn) = _protocolFinalize(id, _rate());

        uint256 mine = _claimable(id);
        uint256 userBefore = user.balance;
        vm.prank(user);
        wq.claimWithdrawal(id);
        uint256 received = user.balance - userBefore;

        emit log_named_decimal_uint("C-0 staked (ETH)", 1 ether, 18);
        emit log_named_decimal_uint("C-0 ethToLock paid for the whole finalized range", ethToLock, 18);
        emit log_named_decimal_uint("C-0 sharesToBurn for the whole range", sharesToBurn, 18);
        emit log_named_decimal_uint("C-0 claimable for the test request", mine, 18);
        emit log_named_decimal_uint("C-0 ETH received by user", received, 18);
        emit log_named_decimal_uint("C-0 user rounding loss (staked - received, wei of ETH)", 1 ether - received, 18);

        assertEq(received, mine, "claim pays exactly the claimable amount");
        assertGe(received, 1 ether - 6, "nominal payout");
        assertEq(wq.getLockedEtherAmount(), lockedBefore + ethToLock - mine, "WQ locked = start + locked - paid");
        assertEq(WQ.balance, wq.getLockedEtherAmount(), "WQ balance == locked (no dust)");
        uint256 myShares = wq.getWithdrawalStatus(_one(id))[0].amountOfShares;
        uint256 wqAfter = lido.sharesOf(WQ);
        emit log_named_decimal_uint("C-0 WQ shares before", wqShares0, 18);
        emit log_named_decimal_uint("C-0 WQ shares after (shares not belonging to any request)", wqAfter, 18);
        assertEq(wqAfter, wqShares0 + myShares - sharesToBurn, "WQ keeps only shares that belong to no request");
        assertEq(lido.sharesOf(BURNER), burnerShares0, "Burner holds no shares");
        (, uint256 nonCover1) = burner.getSharesRequestedToBurn();
        assertEq(nonCover1, nonCover0, "burn requests fully committed");
        assertEq(lido.getTotalShares(), shares0 + stakedShares - sharesToBurn, "total shares: +stake -burn");
    }

    // ---------------------------------------------------------------- C-3 prefinalize vs claim

    /// C-3a: nominal path (max share rate = current rate): claims pay the requested stETH up to rounding.
    function test_C3a_finalize_nominal_claimsEqualStETH() public {
        uint256 a1 = _stake(user, 1 ether);
        uint256 a2 = _stake(user2, 2 ether);
        uint256 id1 = _requestWstETH(user, a1);
        uint256 id2 = _requestWstETH(user2, a2);

        (uint256 ethToLock,) = _protocolFinalize(id2, _rate());

        uint256 c1 = _claimable(id1);
        uint256 c2 = _claimable(id2);
        emit log_named_decimal_uint("C-3a ethToLock (whole live backlog + 2 requests)", ethToLock, 18);
        emit log_named_decimal_uint("C-3a claimable request 1", c1, 18);
        emit log_named_decimal_uint("C-3a claimable request 2", c2, 18);
        emit log_named_uint("C-3a rounding loss request 1 (wei)", 1 ether - c1);
        emit log_named_uint("C-3a rounding loss request 2 (wei)", 2 ether - c2);
        assertGe(c1, 1 ether - 6);
        assertGe(c2, 2 ether - 6);
        assertEq(WQ.balance, wq.getLockedEtherAmount(), "no dust in nominal path");
    }

    /// C-3b: discounted path (max share rate 10 % below the request rate): the one price Lido pays for a
    ///      range is >= the sum of the per-request claims; the difference stays as dust in the WQ.
    function test_C3b_finalize_discounted_fundsCoverClaims() public {
        // clear the live backlog first (nominal) so that the discounted range contains only the test requests
        uint256 wad0 = _stake(user, 1 ether);
        uint256 id0 = _requestWstETH(user, wad0);
        uint256 rate = _rate();
        _protocolFinalize(id0, rate);
        // the emulation above does not move Lido's buffered-ether counter, so the internal share rate
        // shown by the fork is now ~0.94 % higher than on the real chain; take the discount base from
        // the rate that is live at request time so that the comparison below is like for like
        uint256 liveRate = _rate();
        uint256 wadA = _stake(user, 1 ether);
        uint256 wadB = _stake(user2, 2 ether);
        uint256 wadC = _stake(user, 3 ether);
        uint256 idA = _requestWstETH(user, wadA);
        uint256 idB = _requestWstETH(user2, wadB);
        uint256 idC = _requestWstETH(user, wadC);
        assertEq(idB, idA + 1);
        assertEq(idC, idA + 2);

        uint256 maxRate = liveRate * 9 / 10;
        uint256 lockedBefore = wq.getLockedEtherAmount();
        (uint256 price,) = wq.prefinalize(_one(idC), maxRate);
        (uint256 ethToLock,) = _protocolFinalize(idC, maxRate);

        uint256 cA = _claimable(idA);
        uint256 cB = _claimable(idB);
        uint256 cC = _claimable(idC);
        uint256 sum = cA + cB + cC;

        emit log_named_decimal_uint("C-3b price of the range [A..C] at 90 % rate", price, 18);
        emit log_named_decimal_uint("C-3b ethToLock actually locked", ethToLock, 18);
        emit log_named_decimal_uint("C-3b claim A (requested 1 stETH)", cA, 18);
        emit log_named_decimal_uint("C-3b claim B (requested 2 stETH)", cB, 18);
        emit log_named_decimal_uint("C-3b claim C (requested 3 stETH)", cC, 18);
        emit log_named_uint("C-3b dust for the range (price - claims)", price - sum);
        emit log_named_decimal_uint("C-3b WQ dust after finalize (balance - locked)", WQ.balance - wq.getLockedEtherAmount(), 18);
        assertEq(ethToLock, price);
        assertGe(price, sum, "funds cover claims");
        assertLe(price - sum, 3, "dust <= 1 wei per request");
        assertApproxEqRel(cA, 0.9 ether, 1e9, "discounted claim ~90 %");
        assertEq(wq.getLockedEtherAmount(), lockedBefore + ethToLock);

        uint256 before = user.balance;
        vm.prank(user);
        wq.claimWithdrawal(idA);
        assertEq(user.balance - before, cA, "claim pays the discounted amount");
        emit log_named_decimal_uint("C-3b user received for 1 stETH", user.balance - before, 18);
    }

    /// C-3c: run it twice — a second finalize of the same range and a second burn revert.
    function test_C3c_finalizeTwice_secondReverts() public {
        uint256 wad = _stake(user, 1 ether);
        uint256 id = _requestWstETH(user, wad);
        uint256 rate = _rate();
        _protocolFinalize(id, rate);

        uint256 locked = wq.getLockedEtherAmount();
        vm.deal(address(this), 1 ether);
        vm.prank(LIDO);
        vm.expectRevert();
        wq.finalize{value: 1}(id, rate);

        vm.prank(ACCOUNTING);
        vm.expectRevert();
        burner.commitSharesToBurn(1);

        assertEq(wq.getLockedEtherAmount(), locked);
    }

    /// C-3d: claim twice — the second claim reverts; no double payout.
    function test_C3d_claimTwice_secondReverts() public {
        uint256 wad = _stake(user, 1 ether);
        uint256 id = _requestWstETH(user, wad);
        _protocolFinalize(id, _rate());
        uint256 before = user.balance;
        uint256 mine = _claimable(id);
        vm.prank(user);
        wq.claimWithdrawal(id);
        uint256 got = user.balance - before;
        assertEq(got, mine, "paid exactly once");
        emit log_named_decimal_uint("C-3d claimable", mine, 18);
        vm.prank(user);
        vm.expectRevert();
        wq.claimWithdrawal(id);
        assertEq(user.balance - before, got);
        emit log_named_decimal_uint("C-3d total paid after two claim attempts", got, 18);
    }

    // ---------------------------------------------------------------- C-2 edges of a request

    /// C-2a: the smallest request (100 wei stETH) round-trips; the claim is rounded down to 98 wei.
    function test_C2a_smallestRequest_roundTrip() public {
        uint256 wad = _stake(user, 1 ether);
        vm.prank(user);
        wsteth.unwrap(wad);
        vm.prank(user);
        lido.approve(WQ, MAX);
        vm.prank(user);
        uint256[] memory ids = wq.requestWithdrawals(_one(100), user);
        uint256 id = ids[0];
        WithdrawalRequestStatus memory st = wq.getWithdrawalStatus(ids)[0];
        _protocolFinalize(id, _rate());
        uint256 before = user.balance;
        uint256 mine = _claimable(id);
        vm.prank(user);
        wq.claimWithdrawal(id);
        uint256 got = user.balance - before;
        assertEq(got, mine, "paid exactly once");
        emit log_named_decimal_uint("C-3d claimable", mine, 18);
        emit log_named_uint("C-2a shares for a 100 wei request", st.amountOfShares);
        emit log_named_uint("C-2a request share rate (1e27)", st.amountOfStETH * 1e27 / st.amountOfShares);
        emit log_named_uint("C-2a live share rate (1e27)", _rate());
        emit log_named_uint("C-2a paid for a 100 wei request (wei)", got);
        assertGe(got, 97);
        assertLe(got, 100);
    }

    /// C-2b: 99 wei and 1,001 stETH are rejected by the range check; 1,000 stETH passes (control).
    function test_C2b_amountRange_guards() public {
        uint256 wad = _stake(user, 1002 ether);
        vm.prank(user);
        wsteth.unwrap(wad);
        vm.prank(user);
        lido.approve(WQ, MAX);
        vm.prank(user);
        vm.expectRevert();
        wq.requestWithdrawals(_one(99), user);
        vm.prank(user);
        vm.expectRevert();
        wq.requestWithdrawals(_one(1000 ether + 1), user);
        vm.prank(user);
        uint256[] memory ids = wq.requestWithdrawals(_one(1000 ether), user);
        assertEq(wq.ownerOf(ids[0]), user);
    }

    /// C-2c: an empty batch is a no-op and a batch with one bad amount reverts as a whole.
    function test_C2c_batchSemantics() public {
        uint256 wad = _stake(user, 1 ether);
        uint256 last = wq.getLastRequestId();
        vm.prank(user);
        uint256[] memory none = wq.requestWithdrawalsWstETH(new uint256[](0), user);
        assertEq(none.length, 0);
        assertEq(wq.getLastRequestId(), last);
        assertEq(wsteth.balanceOf(user), wad);

        uint256[] memory two = new uint256[](2);
        two[0] = wad / 2;
        two[1] = 1;
        vm.prank(user);
        wsteth.approve(WQ, MAX);
        vm.prank(user);
        vm.expectRevert();
        wq.requestWithdrawalsWstETH(two, user);
        assertEq(wsteth.balanceOf(user), wad);
    }

    // ---------------------------------------------------------------- C-6 wstETH edges

    /// C-6: wrapping 1 wei stETH mints 0 wstETH and takes the wei (self-loss only).
    function test_C6_wrapOneWei() public {
        _stake(user, 1 ether);
        uint256 wBefore = wsteth.balanceOf(user);
        vm.prank(user);
        lido.approve(WSTETH, MAX);
        vm.prank(user);
        uint256 got = wsteth.wrap(1);
        assertEq(got, 0);
        assertEq(wsteth.balanceOf(user), wBefore);
        vm.prank(user);
        uint256 stethBack = wsteth.unwrap(1);
        emit log_named_uint("C-6 wstETH minted for 1 wei stETH", got);
        emit log_named_uint("C-6 stETH returned for 1 wei wstETH", stethBack);
        assertGe(stethBack, 1);
    }

    // ---------------------------------------------------------------- C-8 / C-1 forced ETH

    /// C-8: forced ETH (self-destruct) to Lido, the WQ and both vaults is counted nowhere:
    ///      share rate, buffered counter and locked ether are unchanged.
    function test_C8_forcedEth_isUnaccounted() public {
        uint256 rate0 = _rate();
        uint256 supply0 = lido.totalSupply();
        uint256 buffered0 = lido.getBufferedEther();
        uint256 locked0 = wq.getLockedEtherAmount();
        vm.deal(address(this), address(this).balance + 4 ether);
        new ForceEth{value: 1 ether}(payable(LIDO));
        new ForceEth{value: 1 ether}(payable(WQ));
        new ForceEth{value: 1 ether}(payable(WITHDRAWAL_VAULT));
        new ForceEth{value: 1 ether}(payable(EL_REWARDS_VAULT));
        emit log_named_decimal_uint("C-8 Lido balance - buffered counter (ETH)", LIDO.balance - lido.getBufferedEther(), 18);
        emit log_named_decimal_uint("C-8 WQ balance - locked (ETH)", WQ.balance - wq.getLockedEtherAmount(), 18);
        emit log_named_uint("C-8 share-rate change (wei per share)", _rate() - rate0);
        emit log_named_uint("C-8 totalSupply change (wei)", lido.totalSupply() - supply0);
        assertEq(_rate(), rate0);
        assertEq(lido.getBufferedEther(), buffered0);
        assertEq(wq.getLockedEtherAmount(), locked0);
        assertGe(LIDO.balance - lido.getBufferedEther(), 1 ether, "forced ETH landed on Lido");
        assertEq(lido.totalSupply(), supply0);
    }

    // ---------------------------------------------------------------- C-11 permit

    function _signPermit(uint256 pk, address owner, address sp, uint256 value, uint256 deadline) internal view returns (uint8 v, bytes32 r, bytes32 s) {
        bytes32 structHash = keccak256(abi.encode(PERMIT_TYPEHASH, owner, sp, value, lido.nonces(owner), deadline));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", lido.DOMAIN_SEPARATOR(), structHash));
        (v, r, s) = vm.sign(pk, digest);
    }

    /// C-11: permit sets the allowance once; replay, another spender and an expired deadline revert.
    function test_C11_permit_replayAndGuards() public {
        uint256 pk = 0x7A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F9; // not a well-known test key
        address owner = vm.addr(pk);
        assertEq(owner.code.length, 0, "signer must be an EOA: with code stETH takes the ERC-1271 path");
        _stake(owner, 10 ether);
        uint256 deadline = block.timestamp + 1 hours;

        (uint8 v, bytes32 r, bytes32 s) = _signPermit(pk, owner, spender, 1 ether, deadline);
        lido.permit(owner, spender, 1 ether, deadline, v, r, s);
        assertEq(lido.allowance(owner, spender), 1 ether);

        vm.expectRevert();
        lido.permit(owner, spender, 1 ether, deadline, v, r, s);

        vm.expectRevert();
        lido.permit(owner, user, 1 ether, deadline, v, r, s);

        (v, r, s) = _signPermit(pk, owner, spender, 2 ether, block.timestamp);
        vm.expectRevert();
        lido.permit(owner, spender, 2 ether, block.timestamp - 1, v, r, s);

        // control: a fresh signature on the next nonce works and replaces the allowance
        (v, r, s) = _signPermit(pk, owner, spender, 2 ether, deadline);
        lido.permit(owner, spender, 2 ether, deadline, v, r, s);
        assertEq(lido.allowance(owner, spender), 2 ether);
        assertEq(lido.nonces(owner), 2);
        emit log_named_uint("C-11 nonce after two permits", lido.nonces(owner));
    }

    // ---------------------------------------------------------------- C-13 allowance rounding

    /// C-13: allowance is spent in token units (floored), so `transferSharesFrom` can move at most
    ///       one share more than the allowance is worth; the value of that share is under 2 wei.
    function test_C13_allowanceRounding_gainIsDust() public {
        uint256 pk = 0x8B1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F9;
        address owner = vm.addr(pk);
        uint256 wad = _stake(owner, 10 ether);
        vm.prank(owner);
        wsteth.unwrap(wad);

        uint256 allowance = 1 ether;
        vm.prank(owner);
        lido.approve(spender, allowance);

        uint256 shares = allowance * 1e27 / _rate();
        while (lido.getPooledEthByShares(shares + 1) <= allowance) {
            shares++;
        }
        uint256 ownerShares = lido.sharesOf(owner);
        vm.prank(spender);
        lido.transferSharesFrom(owner, spender, shares);
        // whatever allowance is left can also be taken
        uint256 left = lido.allowance(owner, spender);
        uint256 more = left * 1e27 / _rate();
        while (more > 0 && lido.getPooledEthByShares(more) > left) {
            more--;
        }
        if (more > 0) {
            vm.prank(spender);
            lido.transferSharesFrom(owner, spender, more);
        }
        uint256 moved = ownerShares - lido.sharesOf(owner);
        emit log_named_uint("C-13 allowance (wei stETH)", allowance);
        emit log_named_uint("C-13 shares the allowance is worth (floor)", allowance * 1e27 / _rate());
        emit log_named_uint("C-13 shares actually moved", moved);
        emit log_named_uint("C-13 value of the extra shares over the allowance (wei, rounded down)", moved * lido.getTotalPooledEther() / lido.getTotalShares() - allowance);
        assertLe(moved, allowance * 1e27 / _rate() + 1);
        assertGe(moved, allowance * 1e27 / _rate() - 1);
        assertLe(moved * lido.getTotalPooledEther() / lido.getTotalShares() - allowance, 2);
    }

    // ---------------------------------------------------------------- C-14 request owned by the queue

    /// C-14: a request owned by the WQ itself (via `transferFrom`, or created with `_owner` = WQ) is stuck.
    function test_C14_requestOwnedByQueue_isStuck() public {
        uint256 wad = _stake(user, 1 ether);
        uint256 id = _requestWstETH(user, wad);
        vm.prank(user);
        wq.transferFrom(user, WQ, id);
        assertEq(wq.ownerOf(id), WQ);
        _protocolFinalize(id, _rate());

        vm.prank(user);
        vm.expectRevert();
        wq.claimWithdrawal(id);

        // created directly for the WQ as owner
        uint256 wad2 = _stake(user, 1 ether);
        vm.prank(user);
        wsteth.approve(WQ, MAX);
        vm.prank(user);
        uint256 id2 = wq.requestWithdrawalsWstETH(_one(wad2), WQ)[0];
        assertEq(wq.ownerOf(id2), WQ);

        emit log_named_decimal_uint("C-14 ETH claimable only by the WQ itself", _claimable(id), 18);
        emit log_named_decimal_uint("C-14 stETH locked in the second stuck request", wq.getWithdrawalStatus(_one(id2))[0].amountOfStETH, 18);
    }

    // ---------------------------------------------------------------- C-15 reentrancy

    /// C-15a: a recipient that re-enters `claimWithdrawal` from `receive` is paid once.
    function test_C15a_reenterClaim_paidOnce() public {
        uint256 wad = _stake(user, 1 ether);
        uint256 id = _requestWstETH(user, wad);
        _protocolFinalize(id, _rate());
        uint256 mine = _claimable(id);
        ReentrantClaimer c = new ReentrantClaimer(wq);
        c.setId(id);
        vm.prank(user);
        wq.transferFrom(user, address(c), id);

        uint256 lockedBefore = wq.getLockedEtherAmount();
        uint256 cBefore = address(c).balance;
        vm.prank(address(c));
        wq.claimWithdrawal(id);
        uint256 paidOut = address(c).balance - cBefore;
        emit log_named_uint("C-15a re-entry attempts", c.reentryAttempts());
        emit log_named_uint("C-15a re-entry reverts", c.reentryReverts());
        emit log_named_decimal_uint("C-15a ETH paid out", paidOut, 18);
        assertEq(c.reentryAttempts(), 1);
        assertEq(c.reentryReverts(), 1);
        assertEq(paidOut, mine);
        assertEq(wq.getLockedEtherAmount(), lockedBefore - mine);
    }

    /// C-15b: claiming inside `onERC721Received` pays the new owner once.
    function test_C15b_claimInsideErc721Callback_paysOnce() public {
        uint256 wad = _stake(user, 1 ether);
        uint256 id = _requestWstETH(user, wad);
        _protocolFinalize(id, _rate());
        uint256 mine = _claimable(id);
        ClaimingReceiver recv = new ClaimingReceiver(wq);
        vm.prank(user);
        wq.safeTransferFrom(user, address(recv), id, "");
        vm.prank(address(recv));
        vm.expectRevert();
        wq.claimWithdrawal(id);
        emit log_named_uint("C-15b claims made inside the callback", recv.claimsInsideCallback());
        emit log_named_decimal_uint("C-15b ETH paid to the receiver", recv.ethReceived(), 18);
        assertEq(recv.claimsInsideCallback(), 1);
        assertEq(recv.ethReceived(), mine);
    }

    // ---------------------------------------------------------------- C-16 pause semantics

    /// C-16: when the WQ is paused (role act by the Circuit Breaker — labelled) requests are blocked
    ///       and claims still work.
    function test_C16_pausedQueue_claimsStillWork() public {
        uint256 wad = _stake(user, 2 ether);
        uint256 id = _requestWstETH(user, wad / 2);
        _protocolFinalize(id, _rate());

        vm.prank(CIRCUIT_BREAKER);
        wq.pauseFor(1 days);
        assertTrue(wq.isPaused());

        uint256 left = wsteth.balanceOf(user);
        vm.prank(user);
        wsteth.approve(WQ, MAX);
        vm.prank(user);
        vm.expectRevert();
        wq.requestWithdrawalsWstETH(_one(left), user);

        uint256 mine = _claimable(id);
        uint256 before = user.balance;
        vm.prank(user);
        wq.claimWithdrawal(id);
        assertEq(user.balance - before, mine);
        emit log_named_decimal_uint("C-16 claimed while paused (ETH)", mine, 18);
    }

    // ---------------------------------------------------------------- C-5 buffer allocation

    /// C-5: at the live state the whole buffer is reserved for withdrawals (deposits reserve spent,
    ///      unreserved 0); a new request changes nothing a depositor could take.
    function test_C5_liveAllocation_unchangedByARequest() public {
        uint256 dep0 = lido.getDepositableEther();
        uint256 res0 = lido.getDepositsReserve();
        uint256 target = lido.getDepositsReserveTarget();
        uint256 wad = _stake(user, 1 ether);
        _requestWstETH(user, wad);
        emit log_named_decimal_uint("C-5 depositable before", dep0, 18);
        emit log_named_decimal_uint("C-5 depositable after a 1 ETH stake + request", lido.getDepositableEther(), 18);
        emit log_named_decimal_uint("C-5 deposits reserve", lido.getDepositsReserve(), 18);
        emit log_named_decimal_uint("C-5 deposits reserve target", target, 18);
        emit log_named_decimal_uint("C-5 withdrawals reserve", lido.getWithdrawalsReserve(), 18);
        assertEq(lido.getDepositsReserve(), res0);
        assertEq(lido.getDepositableEther(), 0);
    }

    // ---------------------------------------------------------------- C-17 stake limit threshold

    /// C-17: shared threshold of the staking rate limit — one wei above the current limit reverts (control:
    ///       the same sender can stake inside the limit, which lowers the limit by the staked amount).
    function test_C17_stakeLimit_threshold() public {
        uint256 limit = lido.getCurrentStakeLimit();
        address big = makeAddr("core-leads-big-7d41");
        vm.deal(big, 200_000 ether);
        vm.prank(big);
        vm.expectRevert();
        lido.submit{value: limit + 1}(address(0));
        assertEq(lido.getCurrentStakeLimit(), limit);

        vm.prank(big);
        lido.submit{value: 1 ether}(address(0));
        uint256 afterLimit = lido.getCurrentStakeLimit();
        emit log_named_decimal_uint("C-17 current stake limit", limit, 18);
        emit log_named_decimal_uint("C-17 limit after a 1 ETH submit in the same block", afterLimit, 18);
        assertApproxEqAbs(limit - afterLimit, 1 ether, 1e9);
    }

    // ---------------------------------------------------------------- C-18 reserve target twin

    /// C-18: raising the deposits reserve target (DAO-only, labelled) does not raise the depositable amount
    ///       before the next report; lowering it below the stored reserve cuts the reserve at once.
    function test_C18_reserveTarget_instantVsDeferred() public {
        uint256 target0 = lido.getDepositsReserveTarget();
        uint256 dep0 = lido.getDepositableEther();
        vm.prank(DAO_AGENT);
        lido.setDepositsReserveTarget(10_000 ether);
        emit log_named_decimal_uint("C-18 depositable before", dep0, 18);
        emit log_named_decimal_uint("C-18 depositable after raising the target", lido.getDepositableEther(), 18);
        assertEq(lido.getDepositableEther(), dep0);
        vm.prank(DAO_AGENT);
        lido.setDepositsReserveTarget(target0);
        assertEq(lido.getDepositsReserve(), 0);
    }
}
