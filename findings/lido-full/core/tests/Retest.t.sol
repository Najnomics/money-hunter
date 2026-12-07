// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Test} from "forge-std/Test.sol";

/// @dev Re-tests of earlier audit fixes ("re-test the fixes") on the deployed v4.1.0 bytecode.
///      Lead ids refer to findings/lido-full/core/audits-partB.md (LEAD-B…).

interface ILido {
    function submit(address _referral) external payable returns (uint256);
    function approve(address _spender, uint256 _amount) external returns (bool);
    function sharesOf(address) external view returns (uint256);
    function getTotalPooledEther() external view returns (uint256);
    function getTotalShares() external view returns (uint256);
    function getExternalShares() external view returns (uint256);
    function getExternalEther() external view returns (uint256);
    function getBufferedEther() external view returns (uint256);
    function getWithdrawalsReserve() external view returns (uint256);
    function getDepositsReserve() external view returns (uint256);
    function getDepositsReserveTarget() external view returns (uint256);
    function getDepositableEther() external view returns (uint256);
    function getTotalELRewardsCollected() external view returns (uint256);
    function getBalanceStats()
        external
        view
        returns (uint256 clValidatorsBalanceAtLastReport, uint256 clPendingBalanceAtLastReport, uint256 depositedSinceLastReport, uint256 depositedForCurrentReport);
    function getStakeLimitFullInfo()
        external
        view
        returns (bool isStakingPaused, bool isStakingLimitSet, uint256 currentStakeLimit, uint256 maxStakeLimit, uint256 maxStakeLimitGrowthBlocks, uint256 prevStakeLimit, uint256 prevStakeBlockNumber);
}

interface IWQ {
    function requestWithdrawals(uint256[] calldata _amounts, address _owner) external returns (uint256[] memory requestIds);
    function getLastRequestId() external view returns (uint256);
    function getLastFinalizedRequestId() external view returns (uint256);
    function unfinalizedRequestNumber() external view returns (uint256);
    function unfinalizedStETH() external view returns (uint256);
    function getLockedEtherAmount() external view returns (uint256);
    function getLastCheckpointIndex() external view returns (uint256);
    function bunkerModeSinceTimestamp() external view returns (uint256);
    function isPaused() external view returns (bool);
    function balanceOf(address) external view returns (uint256);
    function safeTransferFrom(address, address, uint256) external;
    function prefinalize(uint256[] calldata _batches, uint256 _maxShareRate) external view returns (uint256 ethToLock, uint256 sharesToBurn);
    function finalize(uint256 _lastRequestIdToBeFinalized, uint256 _maxShareRate) external payable;
    function claimWithdrawal(uint256 _requestId) external;
    function claimWithdrawals(uint256[] calldata _requestIds, uint256[] calldata _hints) external;
    function getWithdrawalStatus(uint256[] calldata _requestIds)
        external
        view
        returns (WithdrawalRequestStatus[] memory statuses);
    function findCheckpointHints(uint256[] calldata _requestIds, uint256 _firstIndex, uint256 _lastIndex)
        external
        view
        returns (uint256[] memory hintIds);
    function onOracleReport(bool _isBunkerModeNow, uint256 _bunkerStartTimestamp, uint256 _currentReportTimestamp) external;
}

interface IOracleFrames {
    function getProcessingState()
        external
        view
        returns (uint256 currentFrameRefSlot, uint256 reportProcessingStartedSlot, uint256 reportProcessingStartedTime, uint256 reportProcessingSlotCounter, bool mainDataSubmitted, bool extraDataSubmitted, uint256 lastReportRefSlot);
}

struct WithdrawalRequestStatus {
    uint256 amountOfStETH;
    uint256 amountOfShares;
    address owner;
    uint256 timestamp;
    bool isFinalized;
    bool isClaimed;
}

struct ReportValues {
    uint256 timestamp;
    uint256 timeElapsed;
    uint256 clValidatorsBalance;
    uint256 clPendingBalance;
    uint256 withdrawalVaultBalance;
    uint256 elRewardsVaultBalance;
    uint256 sharesRequestedToBurn;
    uint256[] withdrawalFinalizationBatches;
    uint256 simulatedShareRate;
}

struct FeeDistribution {
    address[] moduleFeeRecipients;
    uint256[] moduleIds;
    uint256[] moduleSharesToMint;
    uint256 treasurySharesToMint;
}

struct CalculatedValues {
    uint256 withdrawalsVaultTransfer;
    uint256 elRewardsVaultTransfer;
    uint256 etherToFinalizeWQ;
    uint256 sharesToFinalizeWQ;
    uint256 sharesToBurnForWithdrawals;
    uint256 totalSharesToBurn;
    uint256 sharesToMintAsFees;
    FeeDistribution feeDistribution;
    uint256 principalClBalance;
    uint256 preTotalShares;
    uint256 preTotalPooledEther;
    uint256 postInternalShares;
    uint256 postInternalEther;
    uint256 postTotalShares;
    uint256 postTotalPooledEther;
}

interface IAccounting {
    function LIDO_LOCATOR() external view returns (address);
    function simulateOracleReport(ReportValues calldata _report) external view returns (CalculatedValues memory update);
    function handleOracleReport(ReportValues calldata _report) external;
}

interface ILocator {
    function oracleReportSanityChecker() external view returns (address);
    function burner() external view returns (address);
    function treasury() external view returns (address);
    function withdrawalVault() external view returns (address);
    function elRewardsVault() external view returns (address);
    function stakingRouter() external view returns (address);
}

interface ISanity {
    function smoothenTokenRebase(
        uint256 _preInternalEther,
        uint256 _preInternalShares,
        uint256 _preCLBalance,
        uint256 _postCLBalance,
        uint256 _withdrawalVaultBalance,
        uint256 _elRewardsVaultBalance,
        uint256 _sharesRequestedToBurn,
        uint256 _etherToLockForWithdrawals,
        uint256 _newSharesToBurnForWithdrawals
    ) external view returns (uint256 withdrawals, uint256 elRewards, uint256 sharesFromWQToBurn, uint256 sharesToBurn);
    function getMaxPositiveTokenRebase() external view returns (uint256);
    function checkWithdrawalQueueOracleReport(uint256 _lastFinalizableRequestId, uint256 _reportTimestamp) external view;
}

interface IBurner {
    function getSharesRequestedToBurn() external view returns (uint256 coverShares, uint256 nonCoverShares);
    function getExcessStETH() external view returns (uint256);
    function recoverERC20(address _token, uint256 _amount) external;
    function recoverExcessStETH() external returns (uint256);
    function requestBurnShares(address _from, uint256 _sharesAmountToBurn) external;
    function commitSharesToBurn(uint256 _sharesToBurn) external;
}

interface IAlloc {
    function allocate(uint256[] calldata buckets, uint256[] calldata capacities, uint256 allocationSize)
        external
        view
        returns (uint256 allocated, uint256[] memory result);
}

contract ForceEth {
    constructor(address payable to) payable {
        selfdestruct(to);
    }
}

contract Token {
    string public constant name = "T";
    string public constant symbol = "T";
    uint8 public constant decimals = 18;
    mapping(address => uint256) public balanceOf;
    function mint(address to, uint256 a) external {
        balanceOf[to] += a;
    }
    function transfer(address to, uint256 a) external returns (bool) {
        balanceOf[msg.sender] -= a;
        balanceOf[to] += a;
        return true;
    }
}

contract Retest is Test {
    address internal constant LIDO = 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84;
    address internal constant WQ = 0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1;
    address internal constant ACCOUNTING = 0x23ED611be0e1a820978875C0122F92260804cdDf;
    address internal constant ACCOUNTING_ORACLE = 0x852deD011285fe67063a08005c71a85690503Cee;
    address internal constant ALLOC = 0x98F1da239a199574A4F7f371fD8fc0a872022c73;

    address internal alice;
    address internal bob;
    address internal anyone;
    address internal sanity;
    address internal burner;
    address internal treasury;
    address internal wVault;
    address internal elVault;
    address internal stakingRouter;
    uint256 internal elCollectedBefore;

    function setUp() public {
        vm.createSelectFork(vm.envOr("FORK_URL", string("http://127.0.0.1:8547")), 26571064);
        vm.fee(0);
        alice = makeAddr("retest-alice-7d41");
        bob = makeAddr("retest-bob-7d41");
        anyone = makeAddr("retest-anyone-7d41");
        assertTrue(alice.code.length == 0 && bob.code.length == 0 && anyone.code.length == 0, "actor has code");
        vm.deal(alice, 5 ether);
        vm.deal(bob, 5 ether);
        address loc = IAccounting(ACCOUNTING).LIDO_LOCATOR();
        sanity = ILocator(loc).oracleReportSanityChecker();
        burner = ILocator(loc).burner();
        treasury = ILocator(loc).treasury();
        wVault = ILocator(loc).withdrawalVault();
        elVault = ILocator(loc).elRewardsVault();
        stakingRouter = ILocator(loc).stakingRouter();
    }

    function _internalRate() internal view returns (uint256) {
        uint256 ether_ = ILido(LIDO).getTotalPooledEther() - ILido(LIDO).getExternalEther();
        uint256 shares = ILido(LIDO).getTotalShares() - ILido(LIDO).getExternalShares();
        return ether_ * 1e27 / shares;
    }

    /// @param forSimulation simulateOracleReport counts every deposit since the last report as principal,
    ///        handleOracleReport only the deposits made before the reference slot; each report carries its own set
    function _buildReport(uint256 clDelta, uint256[] memory batches, uint256 shareRate, bool forSimulation)
        internal
        view
        returns (ReportValues memory r)
    {
        (uint256 clVal, uint256 clPend, uint256 depSince, uint256 depFor) = ILido(LIDO).getBalanceStats();
        uint256 ts = block.timestamp - 1;
        r.timestamp = ts;
        (,, uint256 lastReportTime,,,,) = IOracleFrames(ACCOUNTING_ORACLE).getProcessingState();
        r.timeElapsed = ts - lastReportTime;
        r.clValidatorsBalance = clVal + clDelta;
        r.clPendingBalance = clPend + (forSimulation ? depSince : depFor); // deposited ETH shows up on the CL as pending balance
        r.withdrawalVaultBalance = wVault.balance;
        r.elRewardsVaultBalance = elVault.balance;
        (uint256 cover, uint256 nonCover) = IBurner(burner).getSharesRequestedToBurn();
        r.sharesRequestedToBurn = cover + nonCover;
        r.withdrawalFinalizationBatches = batches;
        r.simulatedShareRate = shareRate;
    }

    /// @dev The documented user flow: approve the queue, request. Returns the request id.
    function _request(address who, uint256 amount) internal returns (uint256 id) {
        vm.startPrank(who);
        ILido(LIDO).approve(WQ, type(uint256).max);
        id = IWQ(WQ).requestWithdrawals(_one(amount), who)[0];
        vm.stopPrank();
    }

    /// @dev Models the documented daily oracle report. The prank of the AccountingOracle is the report itself,
    ///      not part of any exploit step.
    function _reportAsOracle(uint256 clDelta, uint256[] memory batches) internal returns (CalculatedValues memory c) {
        uint256[] memory none = new uint256[](0);
        CalculatedValues memory probe = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(clDelta, none, 0, true));
        uint256 rate = (probe.postInternalEther + probe.etherToFinalizeWQ) * 1e27 / (probe.postInternalShares + probe.sharesToBurnForWithdrawals);
        c = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(clDelta, batches, rate, true));
        // the rate the sanity checker compares: withdrawals treated as not yet processed
        rate = (c.postInternalEther + c.etherToFinalizeWQ) * 1e27 / (c.postInternalShares + c.sharesToBurnForWithdrawals);
        ReportValues memory r = _buildReport(clDelta, batches, rate, false);
        emit log_named_decimal_uint("postponed withdrawal shares (requested to burn minus allowed)", c.sharesToFinalizeWQ - c.sharesToBurnForWithdrawals, 18);
        vm.startPrank(ACCOUNTING_ORACLE);
        IWQ(WQ).onOracleReport(false, 0, r.timestamp);
        IAccounting(ACCOUNTING).handleOracleReport(r);
        vm.stopPrank();
    }

    /// @dev Passes the request-timestamp margin, tops the buffer up with a stake, finalizes the whole queue by a report.
    function _finalizeAllViaReport() internal returns (CalculatedValues memory c) {
        vm.warp(block.timestamp + 3 days);
        uint256 ts = block.timestamp - 1;
        uint256 lastId = IWQ(WQ).getLastRequestId();
        ISanity(sanity).checkWithdrawalQueueOracleReport(lastId, ts); // reverts if some request is still too fresh
        uint256 available = LIDO.balance + wVault.balance + elVault.balance;
        (uint256 ethToLock,) = IWQ(WQ).prefinalize(_one(lastId), type(uint256).max);
        (, bool limSet, uint256 curLimit,,,,) = ILido(LIDO).getStakeLimitFullInfo();
        uint256 stake = ethToLock + 20 ether > available ? ethToLock + 20 ether - available : 0;
        assertTrue(limSet && stake + 1 ether < curLimit, "stake limit too low for the test");
        vm.deal(address(this), stake + 1 gwei);
        ILido(LIDO).submit{value: stake}(address(0)); // the test contract acts as a staker topping up the buffer
        emit log_named_decimal_uint("staked to fund the backlog (ETH)", stake, 18);
        c = _reportAsOracle(0, _one(IWQ(WQ).getLastRequestId()));
    }

    /// LEAD-B8 / B46 (11 LID-17, 14 HIGH-01), B31 / B7 / B172 (13 Cr-01, 11 LID-1, 13 M-04),
    /// B10 / B13 / B55 (limiter with a real finalization), B14 (vault collection).
    function test_R1_reportRewardsThenFinalize_mixedEntryRates() public {
        uint256 rate0 = _internalRate();
        emit log_named_decimal_uint("R1 internal share rate start", rate0, 27);

        // alice requests 1 stETH at rate0
        vm.prank(alice);
        ILido(LIDO).submit{value: 3 ether}(address(0));
        uint256 idA = _request(alice, 1 ether);
        WithdrawalRequestStatus[] memory stA = IWQ(WQ).getWithdrawalStatus(_one(idA));
        assertEq(stA[0].amountOfStETH, 1 ether, "A stETH");

        // report 1: rewards of +0.01% of the CL balance, no finalization
        (uint256 clVal,, uint256 depSince0, uint256 depFor0) = ILido(LIDO).getBalanceStats();
        uint256 delta = clVal / 10_000;
        uint256[] memory none = new uint256[](0);
        uint256 lidoBalBefore = LIDO.balance;
        elCollectedBefore = ILido(LIDO).getTotalELRewardsCollected();
        uint256 pooledBefore = ILido(LIDO).getTotalPooledEther();
        assertEq(lidoBalBefore, ILido(LIDO).getBufferedEther(), "buffered counter != balance before");
        CalculatedValues memory c1 = _reportAsOracle(delta, none);
        emit log_named_decimal_uint("R1 report1 CL rewards (ETH)", delta, 18);
        emit log_named_decimal_uint("R1 report1 withdrawals vault pulled (ETH)", c1.withdrawalsVaultTransfer, 18);
        emit log_named_decimal_uint("R1 report1 EL rewards pulled (ETH)", c1.elRewardsVaultTransfer, 18);
        emit log_named_decimal_uint("R1 report1 fees minted (shares)", c1.sharesToMintAsFees, 18);
        _afterReport1(pooledBefore, delta, lidoBalBefore, depSince0, c1);

        uint256 rate1 = _internalRate();
        emit log_named_decimal_uint("R1 internal share rate after report 1", rate1, 27);
        assertGt(rate1, rate0, "rate did not rise");
        assertLt(rate1 - rate0, (rate0 * 11) / 10_000, "rebase above 0.11%");

        // bob requests 1 stETH at rate1
        vm.prank(bob);
        ILido(LIDO).submit{value: 3 ether}(address(0));
        uint256 idB = _request(bob, 1 ether);
        WithdrawalRequestStatus[] memory stB = IWQ(WQ).getWithdrawalStatus(_one(idB));
        assertGt(stA[0].amountOfShares, stB[0].amountOfShares, "entry rates not different"); // bob gets fewer shares per stETH at the higher rate

        // three days pass, a staker tops up the buffer, report 2 has no rewards and finalizes the whole queue
        CalculatedValues memory c2 = _finalizeAllViaReport();
        emit log_named_decimal_uint("R1 report2 ether locked for withdrawals (ETH)", c2.etherToFinalizeWQ, 18);
        emit log_named_decimal_uint("R1 report2 WQ shares to burn", c2.sharesToFinalizeWQ, 18);
        emit log_named_decimal_uint("R1 report2 WQ shares allowed to burn", c2.sharesToBurnForWithdrawals, 18);
        emit log_named_decimal_uint("R1 report2 fees minted (shares)", c2.sharesToMintAsFees, 18);
        assertEq(c2.sharesToBurnForWithdrawals, c2.sharesToFinalizeWQ, "limiter postponed withdrawal shares");
        assertEq(c2.sharesToMintAsFees, 0, "fees on a report without rewards");
        assertEq(IWQ(WQ).unfinalizedRequestNumber(), 0, "queue not fully finalized");
        assertGe(IWQ(WQ).getLockedEtherAmount(), c2.etherToFinalizeWQ, "locked ether below the amount just locked");
        assertEq(IWQ(WQ).getLockedEtherAmount(), WQ.balance, "locked ether != queue balance"); // the 24,564.66 ETH locked before are included in both
        assertEq(ILido(LIDO).getBufferedEther(), LIDO.balance, "buffered counter != balance after report 2");
        assertEq(ILido(LIDO).getWithdrawalsReserve(), 0, "withdrawals reserve after full finalization");
        (uint256 cover, uint256 nonCover) = IBurner(burner).getSharesRequestedToBurn();
        assertEq(cover + nonCover, 0, "burner backlog left");

        uint256 rate2 = _internalRate();
        emit log_named_decimal_uint("R1 internal share rate after report 2", rate2, 27);

        // each request pays at its own entry rate
        uint256 aBefore = alice.balance;
        uint256 bBefore = bob.balance;
        vm.prank(alice);
        IWQ(WQ).claimWithdrawal(idA);
        vm.prank(bob);
        IWQ(WQ).claimWithdrawal(idB);
        uint256 payA = alice.balance - aBefore;
        uint256 payB = bob.balance - bBefore;
        assertApproxEqAbs(payA, 1 ether, 8, "alice payout");
        assertApproxEqAbs(payB, 1 ether, 8, "bob payout");
        assertLe(payA > payB ? payA - payB : payB - payA, 2, "payouts differ by more than rounding: cross-subsidy");
        emit log_named_uint("R1 alice payout (wei, expected 1e18 minus rounding)", payA);
        emit log_named_uint("R1 bob payout (wei)", payB);
        assertTrue(IWQ(WQ).getWithdrawalStatus(_one(idA))[0].isClaimed, "A not claimed");
        assertEq(IWQ(WQ).balanceOf(alice), 0, "A NFT still counted"); // LEAD-B16 / B47
    }

    /// @dev State of Lido right after a report: vaults drained, buffer counter equal to the balance, deposit counters cleared.
    function _afterReport1(uint256 pooledBefore, uint256 delta, uint256 lidoBalBefore, uint256 depSince0, CalculatedValues memory c1) internal {
        assertEq(wVault.balance, 0, "withdrawals vault not drained");
        assertEq(elVault.balance, 0, "EL rewards vault not drained");
        assertEq(ILido(LIDO).getBufferedEther(), lidoBalBefore + c1.withdrawalsVaultTransfer + c1.elRewardsVaultTransfer, "buffered counter");
        assertEq(ILido(LIDO).getBufferedEther(), LIDO.balance, "buffered counter != balance");
        // the counters add the requested amounts; the vaults delivered exactly those (R-6 of the leads register)
        assertEq(ILido(LIDO).getTotalELRewardsCollected() - elCollectedBefore, c1.elRewardsVaultTransfer, "EL rewards counter");
        emit log_named_decimal_uint("R1 EL rewards counter delta (ETH)", ILido(LIDO).getTotalELRewardsCollected() - elCollectedBefore, 18);
        // deposits sit in two counters; the report moves them into the CL balance
        (, uint256 clPend1, uint256 depSince1, uint256 depFor1) = ILido(LIDO).getBalanceStats();
        emit log_named_decimal_uint("R1 before report1 deposited for current report (ETH)", depSince0, 18);
        emit log_named_decimal_uint("R1 after report1 deposited since last report / for current report (ETH)", depSince1 + depFor1, 18);
        emit log_named_decimal_uint("R1 after report1 CL pending balance (ETH)", clPend1, 18);
        assertEq(depSince1, 0, "deposited counter not cleared");
        assertEq(depFor1, 0, "deposited counter not cleared");
        // external ether (vaults' stETH backing) is revalued at the new share rate: pooled ether rises by more than the rewards
        uint256 rewards = delta + c1.withdrawalsVaultTransfer + c1.elRewardsVaultTransfer;
        uint256 gap = ILido(LIDO).getTotalPooledEther() - pooledBefore - rewards;
        emit log_named_decimal_uint("R1 revaluation of external ether at the new rate (ETH)", gap, 18);
        assertGt(gap, 0, "no revaluation");
        assertLt(gap, rewards, "pooled ether moved by more than the rewards");
    }

    /// LEAD-B10 / B32 (11 LID-20, 13 Cr-02): a withdrawal is neutral for the limiter.
    function test_R2_limiter_withdrawalIsNeutral() public {
        uint256 e0 = ILido(LIDO).getTotalPooledEther() - ILido(LIDO).getExternalEther();
        uint256 s0 = ILido(LIDO).getTotalShares() - ILido(LIDO).getExternalShares();
        emit log_named_decimal_uint("R2 max positive token rebase (1e9 base)", ISanity(sanity).getMaxPositiveTokenRebase(), 9);
        uint256 cl = ILido(LIDO).getTotalPooledEther();
        uint256[3] memory frac = [uint256(40_000 ether), e0 * 2 / 100, e0 / 10];
        for (uint256 i; i < frac.length; ++i) {
            uint256 w = frac[i];
            uint256 wShares = w * 1e27 / _internalRate();
            (uint256 wv, uint256 el,, uint256 toBurn) =
                ISanity(sanity).smoothenTokenRebase(e0 + w, s0 + wShares, cl, cl, 0, 0, 0, w, wShares);
            emit log_named_decimal_uint("R2 withdrawn ETH", w, 18);
            emit log_named_decimal_uint("R2 shares to burn for it", toBurn, 18);
            emit log_named_decimal_uint("R2 shares requested", wShares, 18);
            assertEq(wv, 0, "vault");
            assertEq(el, 0, "el");
            assertEq(toBurn, wShares, "withdrawal shares postponed");
        }
    }

    /// LEAD-B10 / B18 (11 LID-20, LID-22): rewards at the limit, how much is postponed.
    function test_R3_limiter_rewardsAtLimit() public {
        uint256 e0 = ILido(LIDO).getTotalPooledEther() - ILido(LIDO).getExternalEther();
        uint256 s0 = ILido(LIDO).getTotalShares() - ILido(LIDO).getExternalShares();
        uint256 r = ISanity(sanity).getMaxPositiveTokenRebase();
        uint256 cl = ILido(LIDO).getTotalPooledEther();
        uint256 w = e0 * 2 / 100;
        uint256 wShares = w * 1e27 / _internalRate();
        uint256 el = e0 / 100; // 1% of TVL offered as EL rewards
        (, uint256 elTaken,, uint256 toBurn) = ISanity(sanity).smoothenTokenRebase(e0, s0, cl, cl, 0, el, 0, w, wShares);
        emit log_named_decimal_uint("R3 EL rewards offered", el, 18);
        emit log_named_decimal_uint("R3 EL rewards allowed", elTaken, 18);
        emit log_named_decimal_uint("R3 shares to burn", toBurn, 18);
        emit log_named_decimal_uint("R3 shares needed", wShares, 18);
        assertEq(elTaken, e0 * r / 1e9, "rebase cap");
        assertGe(wShares - toBurn, wShares * r / 1e9 / 2, "shortfall smaller than R/2 of the burn");
        assertLe(wShares - toBurn, wShares * r / 1e9 + 1, "shortfall larger than R of the burn");
    }

    /// LEAD-B8 / B46: the checker talks to the real queue.
    function test_R4_wqCheck_controlAndFreshRequest() public {
        uint256 ts = block.timestamp - 1;
        ISanity(sanity).checkWithdrawalQueueOracleReport(IWQ(WQ).getLastFinalizedRequestId(), ts); // control: nothing new
        vm.prank(alice);
        ILido(LIDO).submit{value: 3 ether}(address(0));
        uint256 id = _request(alice, 1 ether);
        vm.expectRevert();
        ISanity(sanity).checkWithdrawalQueueOracleReport(id, ts); // a fresh request is not finalizable
    }

    /// LEAD-B9 (11 LID-2): forced ETH to the StakingRouter.
    function test_R5_forcedEthToStakingRouter_staysThere() public {
        uint256 before = stakingRouter.balance;
        uint256 lidoBefore = LIDO.balance;
        new ForceEth{value: 1 ether}(payable(stakingRouter));
        assertGe(stakingRouter.balance, before + 1 ether, "forced ETH did not land"); // the self-destructed helper also forwards its gas leftovers
        assertEq(LIDO.balance, lidoBefore, "Lido balance touched");
        emit log_named_decimal_uint("R5 ETH now stuck in StakingRouter (attacker's own funds)", stakingRouter.balance, 18);
    }

    /// LEAD-B49 (14 HIGH-04), library level: one module at capacity does not block the others.
    function test_R6_allocation_oneModuleAtCapacity() public {
        uint256[] memory buckets = new uint256[](3);
        uint256[] memory caps = new uint256[](3);
        buckets[0] = 100;
        buckets[1] = 50;
        buckets[2] = 100;
        caps[0] = 100; // at capacity (e.g. paused)
        caps[1] = 200;
        caps[2] = 200;
        (uint256 allocated, uint256[] memory res) = IAlloc(ALLOC).allocate(buckets, caps, 150);
        assertEq(allocated, 150, "allocated");
        assertEq(res[0], 100, "full module");
        assertEq(res[1], 150, "module 1");
        assertEq(res[2], 150, "module 2");
        emit log_named_uint("R6 result module1", res[1]);
        emit log_named_uint("R6 result module2", res[2]);
    }

    /// LEAD-B41 / B50 (13 L-01, 14 HIGH-05), B63 (14 INFO-03).
    function test_R7_nft_selfTransferAndMismatchedArrays() public {
        vm.prank(alice);
        ILido(LIDO).submit{value: 3 ether}(address(0));
        uint256 id = _request(alice, 1 ether);
        assertEq(IWQ(WQ).balanceOf(alice), 1, "balance before");
        vm.prank(alice);
        vm.expectRevert();
        IWQ(WQ).safeTransferFrom(alice, alice, id);
        assertEq(IWQ(WQ).balanceOf(alice), 1, "balance after failed self-transfer");
        uint256[] memory ids = new uint256[](2);
        uint256[] memory hints = new uint256[](1);
        ids[0] = id;
        ids[1] = id;
        vm.prank(alice);
        vm.expectRevert();
        IWQ(WQ).claimWithdrawals(ids, hints);
    }

    /// LEAD-B16 / B47 (11 LID-9, 14 HIGH-02): claimed NFTs leave the balance.
    function test_R8_balanceOf_afterClaim() public {
        assertTrue(IWQ(WQ).getLastRequestId() > IWQ(WQ).getLastFinalizedRequestId(), "nothing to finalize");
        vm.startPrank(alice);
        ILido(LIDO).submit{value: 3 ether}(address(0));
        vm.stopPrank();
        uint256 id = _request(alice, 1 ether);
        assertEq(IWQ(WQ).balanceOf(alice), 1, "balance before");
        _finalizeAllViaReport();
        uint256[] memory ids = _one(id);
        uint256[] memory hints = IWQ(WQ).findCheckpointHints(ids, 1, IWQ(WQ).getLastCheckpointIndex());
        assertTrue(IWQ(WQ).getWithdrawalStatus(ids)[0].isFinalized, "not finalized");
        vm.prank(alice);
        IWQ(WQ).claimWithdrawals(ids, hints);
        assertEq(IWQ(WQ).balanceOf(alice), 0, "balance after claim");
        assertTrue(IWQ(WQ).getWithdrawalStatus(ids)[0].isClaimed, "not claimed");
    }

    /// LEAD-B62 (14 INFO-02) and the stETH guard: what a plain account can move out of the Burner.
    function test_R9_burnerRecovery() public {
        Token t = new Token();
        t.mint(address(this), 1 ether);
        t.transfer(burner, 1 ether);
        assertEq(t.balanceOf(burner), 1 ether, "token not in burner");
        vm.prank(anyone);
        IBurner(burner).recoverERC20(address(t), 1 ether);
        assertEq(t.balanceOf(burner), 0, "token left");
        assertEq(t.balanceOf(treasury), 1 ether, "treasury did not get it");
        vm.prank(anyone);
        vm.expectRevert();
        IBurner(burner).recoverERC20(LIDO, 1); // stETH has its own guarded function
        uint256 excess = IBurner(burner).getExcessStETH();
        emit log_named_decimal_uint("R9 burner excess stETH before", excess, 18);
        (uint256 cover, uint256 nonCover) = IBurner(burner).getSharesRequestedToBurn();
        emit log_named_decimal_uint("R9 burner shares requested (cover + non-cover)", cover + nonCover, 18);
        assertApproxEqAbs(ILido(LIDO).sharesOf(burner), cover + nonCover + excess, 1e9, "burner composition");
    }

    /// LEAD-B149 / B26: every address the locator hands out is a deployed contract.
    function test_R10_locatorAddressesHaveCode() public {
        string[24] memory names = [
            "accounting", "accountingOracle", "burner", "consolidationGateway", "depositSecurityModule",
            "elRewardsVault", "lazyOracle", "lido", "operatorGrid", "oracleDaemonConfig",
            "oracleReportSanityChecker", "postTokenRebaseReceiver", "predepositGuarantee", "stakingRouter",
            "topUpGateway", "treasury", "triggerableWithdrawalsGateway", "validatorExitDelayVerifier",
            "validatorsExitBusOracle", "vaultFactory", "vaultHub", "withdrawalQueue", "withdrawalVault",
            "wstETH"
        ];
        address loc = IAccounting(ACCOUNTING).LIDO_LOCATOR();
        uint256 withCode;
        for (uint256 i; i < names.length; ++i) {
            (bool ok, bytes memory ret) = loc.staticcall(abi.encodePacked(bytes4(keccak256(bytes(string.concat(names[i], "()"))))));
            assertTrue(ok && ret.length == 32, string.concat("getter failed: ", names[i]));
            if (abi.decode(ret, (address)).code.length > 0) {
                withCode++;
            } else {
                emit log_string(string.concat("R10 EMPTY locator entry: ", names[i]));
            }
        }
        emit log_named_uint("R10 locator entries with code / total", withCode);
        assertEq(withCode, names.length, "a locator entry has no code");
    }

    function _one(uint256 v) internal pure returns (uint256[] memory a) {
        a = new uint256[](1);
        a[0] = v;
    }

    receive() external payable {}
}
