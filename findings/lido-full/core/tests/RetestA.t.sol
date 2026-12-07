// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.25;

// Re-tests of prior-audit leads from reports 03 and 08 (core/audits-partA.md), on a mainnet fork (block 26571064).
// Rules: transactions only. Role pranks model documented acts (the daily oracle report, the emergency bad-debt act)
// and are labelled where used; they are never an exploit step.

import {Test} from "forge-std/Test.sol";

interface ILido {
    function getTotalPooledEther() external view returns (uint256);
    function getTotalShares() external view returns (uint256);
    function getExternalShares() external view returns (uint256);
    function getExternalEther() external view returns (uint256);
    function sharesOf(address) external view returns (uint256);
    function getBufferedEther() external view returns (uint256);
    function getTotalELRewardsCollected() external view returns (uint256);
    function getBalanceStats()
        external
        view
        returns (uint256 clValidatorsBalanceAtLastReport, uint256 clPendingBalanceAtLastReport, uint256 depositedSinceLastReport, uint256 depositedForCurrentReport);
    function internalizeExternalBadDebt(uint256 _amountOfShares) external;
}

interface IWQ {
    function onOracleReport(bool _isBunkerModeNow, uint256 _bunkerStartTimestamp, uint256 _currentReportTimestamp) external;
}

interface IOracleFrames {
    function getProcessingState()
        external
        view
        returns (uint256 currentFrameRefSlot, uint256 reportProcessingStartedSlot, uint256 reportProcessingStartedTime, uint256 reportProcessingSlotCounter, bool mainDataSubmitted, bool extraDataSubmitted, uint256 lastReportRefSlot);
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
    function burner() external view returns (address);
    function withdrawalVault() external view returns (address);
    function elRewardsVault() external view returns (address);
}

interface IBurner {
    function getSharesRequestedToBurn() external view returns (uint256 coverShares, uint256 nonCoverShares);
}

interface IELVault {
    function withdrawRewards(uint256 _maxAmount) external returns (uint256 amount);
}

contract RetestA is Test {
    address internal constant LIDO = 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84;
    address internal constant ACCOUNTING = 0x23ED611be0e1a820978875C0122F92260804cdDf;
    address internal constant ACCOUNTING_ORACLE = 0x852deD011285fe67063a08005c71a85690503Cee;
    address internal constant WQ = 0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1;

    address internal anyone;
    address internal elVault;
    address internal wVault;
    address internal burner;

    function setUp() public {
        vm.createSelectFork(vm.envOr("FORK_URL", string("http://127.0.0.1:8547")), 26571064);
        vm.fee(0);
        anyone = makeAddr("retestA-anyone-9c17");
        assertTrue(anyone.code.length == 0, "actor has code");
        address loc = IAccounting(ACCOUNTING).LIDO_LOCATOR();
        burner = ILocator(loc).burner();
        wVault = ILocator(loc).withdrawalVault();
        elVault = ILocator(loc).elRewardsVault();
    }

    function _buildReport(uint256 clDelta, uint256[] memory batches, uint256 shareRate, bool forSimulation, uint256 elBalance)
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
        r.clPendingBalance = clPend + (forSimulation ? depSince : depFor);
        r.withdrawalVaultBalance = wVault.balance;
        r.elRewardsVaultBalance = elBalance;
        (uint256 cover, uint256 nonCover) = IBurner(burner).getSharesRequestedToBurn();
        r.sharesRequestedToBurn = cover + nonCover;
        r.withdrawalFinalizationBatches = batches;
        r.simulatedShareRate = shareRate;
    }

    /// @dev Models the documented daily oracle report. The prank of the AccountingOracle is the report itself.
    function _report(uint256 clDelta, uint256 elBalance) internal returns (CalculatedValues memory c) {
        uint256[] memory none = new uint256[](0);
        CalculatedValues memory probe = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(clDelta, none, 0, true, elBalance));
        uint256 rate = (probe.postInternalEther + probe.etherToFinalizeWQ) * 1e27 / (probe.postInternalShares + probe.sharesToBurnForWithdrawals);
        c = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(clDelta, none, rate, true, elBalance));
        rate = (c.postInternalEther + c.etherToFinalizeWQ) * 1e27 / (c.postInternalShares + c.sharesToBurnForWithdrawals);
        ReportValues memory r = _buildReport(clDelta, none, rate, false, elBalance);
        vm.startPrank(ACCOUNTING_ORACLE);
        IWQ(WQ).onOracleReport(false, 0, r.timestamp);
        IAccounting(ACCOUNTING).handleOracleReport(r);
        vm.stopPrank();
    }

    /// 03 L-11 (acknowledged: the return value of the EL-rewards pull is ignored). New consequence tested: a third party
    /// empties the vault before a report, or a report asks for more than the vault holds.
    function test_A_L11_elRewardsPull_gatesHold() public {
        uint256 vaultBalance = elVault.balance;
        emit log_named_decimal_uint("A-L11 EL rewards vault balance (ETH)", vaultBalance, 18);

        // gate 1: only Lido can pull from the vault
        vm.prank(anyone);
        vm.expectRevert("ONLY_LIDO_CAN_WITHDRAW");
        IELVault(elVault).withdrawRewards(1);
        assertTrue(elVault.balance == vaultBalance, "vault balance changed");

        // gate 2: a report quoting one wei more than the vault holds is rejected
        (uint256 clVal,,,) = ILido(LIDO).getBalanceStats();
        uint256 delta = clVal / 10_000;
        {
            uint256[] memory none = new uint256[](0);
            CalculatedValues memory probe = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(delta, none, 0, true, vaultBalance + 1));
            uint256 rate = (probe.postInternalEther + probe.etherToFinalizeWQ) * 1e27 / (probe.postInternalShares + probe.sharesToBurnForWithdrawals);
            ReportValues memory r = _buildReport(delta, none, rate, false, vaultBalance + 1);
            vm.startPrank(ACCOUNTING_ORACLE);
            IWQ(WQ).onOracleReport(false, 0, r.timestamp);
            vm.expectRevert(abi.encodeWithSelector(bytes4(keccak256("IncorrectELRewardsVaultBalance(uint256)")), vaultBalance));
            IAccounting(ACCOUNTING).handleOracleReport(r);
            vm.stopPrank();
        }
        assertTrue(elVault.balance == vaultBalance, "vault balance changed after the rejected report");

        // control: the report with the true balance passes and the counter grows by exactly what was pulled
        uint256 collectedBefore = ILido(LIDO).getTotalELRewardsCollected();
        CalculatedValues memory c = _report(delta, vaultBalance);
        emit log_named_decimal_uint("A-L11 EL rewards pulled by the control report (ETH)", c.elRewardsVaultTransfer, 18);
        assertTrue(ILido(LIDO).getTotalELRewardsCollected() - collectedBefore == c.elRewardsVaultTransfer, "counter != amount pulled");
        assertTrue(elVault.balance == vaultBalance - c.elRewardsVaultTransfer, "vault lost more or less than pulled");
    }

    /// 03 M-1 (acknowledged: the accounting of internalized bad debt may overestimate the loss). Measures what the
    /// documented emergency act does to the totals. The prank of Accounting models that act; it is not an exploit step.
    function test_A_M1_internalizeExternalBadDebt_measured() public {
        uint256 pe = ILido(LIDO).getTotalPooledEther();
        uint256 ts = ILido(LIDO).getTotalShares();
        uint256 es = ILido(LIDO).getExternalShares();
        uint256 ishares = ts - es;
        uint256 iether = pe - ILido(LIDO).getExternalEther();
        uint256 x = 1_000 ether; // shares to internalize (external shares at the fork block: about 4,512 ether)
        assertTrue(es >= x, "x above external shares");
        uint256 debtValue = x * iether / ishares; // what the internalized shares were worth
        // what the accounting does: every share, the remaining external ones included, is revalued at the lower internal rate
        uint256 expectedDrop = x * iether * ts / (ishares * (ishares + x));

        vm.prank(ACCOUNTING);
        ILido(LIDO).internalizeExternalBadDebt(x);

        uint256 peAfter = ILido(LIDO).getTotalPooledEther();
        uint256 drop = pe - peAfter;
        emit log_named_decimal_uint("A-M1 shares internalized", x, 18);
        emit log_named_decimal_uint("A-M1 total pooled ether drop (ETH)", drop, 18);
        emit log_named_decimal_uint("A-M1 x times the internal rate before the call (ETH)", debtValue, 18);
        emit log_named_decimal_uint("A-M1 drop if every share takes the lower internal rate (ETH)", expectedDrop, 18);
        emit log_named_decimal_uint("A-M1 excess over the value of the shares (ETH)", drop - debtValue, 18);
        emit log_named_decimal_uint("A-M1 remaining external shares / internal shares after (1e9)", (es - x) * 1e9 / (ishares + x), 9);
        emit log_named_decimal_uint("A-M1 external ether after (ETH)", ILido(LIDO).getExternalEther(), 18);
        assertTrue(ILido(LIDO).getTotalShares() == ts, "total shares changed");
        assertTrue(ILido(LIDO).getExternalShares() == es - x, "external shares");
        uint256 diff = drop > expectedDrop ? drop - expectedDrop : expectedDrop - drop;
        emit log_named_uint("A-M1 absolute difference to the formula (wei)", diff);
        assertTrue(diff <= 3, "drop differs from every-share-revaluation by more than rounding");
        assertTrue(drop > debtValue, "no excess measured");

        // only Accounting can call it
        vm.prank(anyone);
        vm.expectRevert("APP_AUTH_FAILED");
        ILido(LIDO).internalizeExternalBadDebt(x);
    }
}
