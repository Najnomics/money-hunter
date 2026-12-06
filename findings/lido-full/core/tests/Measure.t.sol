// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Test} from "forge-std/Test.sol";

/// @dev Step 6 of the template ("measure reality"): every live value of the core protocol that a
///      user, keeper or oracle can be measured against, read from the fork in one run.
interface ILidoViews {
    function totalSupply() external view returns (uint256);
    function getTotalShares() external view returns (uint256);
    function getExternalShares() external view returns (uint256);
    function getExternalEther() external view returns (uint256);
    function getMaxExternalRatioBP() external view returns (uint256);
    function getBufferedEther() external view returns (uint256);
    function getDepositsReserve() external view returns (uint256);
    function getDepositsReserveTarget() external view returns (uint256);
    function getWithdrawalsReserve() external view returns (uint256);
    function getDepositableEther() external view returns (uint256);
    function getTotalELRewardsCollected() external view returns (uint256);
    function getTotalPooledEther() external view returns (uint256);
    function isStopped() external view returns (bool);
    function isStakingPaused() external view returns (bool);
    function canDeposit() external view returns (bool);
    function getStakeLimitFullInfo()
        external
        view
        returns (bool isStakingPaused, bool isStakingLimitSet, uint256 currentStakeLimit, uint256 maxStakeLimit, uint256 maxStakeLimitGrowthBlocks, uint256 prevStakeLimit, uint256 prevStakeBlockNumber);
    function getBalanceStats()
        external
        view
        returns (uint256 clValidatorsBalanceAtLastReport, uint256 clPendingBalanceAtLastReport, uint256 depositedSinceLastReport, uint256 depositedForCurrentReport);
}

interface IWQViews {
    function getLastRequestId() external view returns (uint256);
    function getLastFinalizedRequestId() external view returns (uint256);
    function getLockedEtherAmount() external view returns (uint256);
    function getLastCheckpointIndex() external view returns (uint256);
    function unfinalizedRequestNumber() external view returns (uint256);
    function unfinalizedStETH() external view returns (uint256);
    function isPaused() external view returns (bool);
    function isBunkerModeActive() external view returns (bool);
    function bunkerModeSinceTimestamp() external view returns (uint256);
    function lastReportTimestamp() external view returns (uint256);
}

interface IOracleViews {
    function getCurrentFrame() external view returns (uint256 refSlot, uint256 refSlotTimestamp);
    function getLastProcessingRefSlot() external view returns (uint256);
    function getProcessingState()
        external
        view
        returns (uint256 currentFrameRefSlot, uint256 reportProcessingStartedSlot, uint256 reportProcessingStartedTime, uint256 reportProcessingSlotCounter, bool mainDataSubmitted, bool extraDataSubmitted, uint256 lastReportRefSlot);
    function SLOTS_PER_FRAME() external view returns (uint256);
    function SECONDS_PER_SLOT() external view returns (uint256);
    function getChainConfig() external view returns (uint256 slotsPerEpoch, uint256 secondsPerSlot, uint256 genesisTime, uint256 epochsPerFrame);
}

interface ISRViews {
    function getStakingModules() external view returns (bytes memory);
    function getStakingModulesCount() external view returns (uint256);
    function getTotalActiveValidatorBalance() external view returns (uint256);
    function getTotalFeeE4Precision() external view returns (uint16);
    function getMaxTopUpPerBlockGwei() external view returns (uint64);
}

interface IDSMViews {
    function isDepositsPaused() external view returns (bool);
    function getGuardianQuorum() external view returns (uint256);
    function getPauseIntentValidityPeriodBlocks() external view returns (uint256);
    function getLastDepositBlock() external view returns (uint256);
}

interface IBurnerViews {
    function getSharesRequestedToBurn() external view returns (uint256 coverShares, uint256 nonCoverShares);
    function getExcessStETH() external view returns (uint256);
}

contract Measure is Test {
    address internal constant LIDO = 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84;
    address internal constant WQ = 0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1;
    address internal constant ACCOUNTING_ORACLE = 0x852deD011285fe67063a08005c71a85690503Cee;
    address internal constant STAKING_ROUTER = 0xFdDf38947aFB03C621C71b06C9C70bce73f12999;
    address internal constant DSM = 0x39BB5d491e98A44D1bfe8047A737a81E296a63E0;
    address internal constant BURNER = 0xE76c52750019b80B43E36DF30bf4060EB73F573a;
    address internal constant WITHDRAWAL_VAULT = 0xB9D7934878B5FB9610B3fE8A5e441e8fad7E293f;
    address internal constant EL_REWARDS_VAULT = 0x388C818CA8B9251b393131C08a736A67ccB19297;
    address internal constant TOKEN_RATE_NOTIFIER = 0xbe05d12Fd10919F1881125006523452F6aFF791b;

    function test_measure_liveState() public {
        ILidoViews lido = ILidoViews(LIDO);
        IWQViews wq = IWQViews(WQ);
        IOracleViews oracle = IOracleViews(ACCOUNTING_ORACLE);

        emit log_named_uint("block number", block.number);
        emit log_named_uint("block timestamp", block.timestamp);

        emit log_string("--- Lido ---");
        emit log_named_decimal_uint("stETH totalSupply", lido.totalSupply(), 18);
        emit log_named_decimal_uint("total shares", lido.getTotalShares(), 18);
        emit log_named_decimal_uint("internal shares", lido.getTotalShares() - lido.getExternalShares(), 18);
        emit log_named_decimal_uint("external shares", lido.getExternalShares(), 18);
        emit log_named_decimal_uint("external ether", lido.getExternalEther(), 18);
        emit log_named_decimal_uint("internal share rate (1e18 per share)", lido.getTotalPooledEther() * 1e18 / lido.getTotalShares(), 18);
        emit log_named_uint("maxExternalRatioBP", lido.getMaxExternalRatioBP());
        emit log_named_decimal_uint("contract ETH balance", LIDO.balance, 18);
        emit log_named_decimal_uint("buffered ether (counter)", lido.getBufferedEther(), 18);
        emit log_named_decimal_uint("deposits reserve", lido.getDepositsReserve(), 18);
        emit log_named_decimal_uint("deposits reserve target", lido.getDepositsReserveTarget(), 18);
        emit log_named_decimal_uint("withdrawals reserve", lido.getWithdrawalsReserve(), 18);
        emit log_named_decimal_uint("depositable ether", lido.getDepositableEther(), 18);
        emit log_named_decimal_uint("total EL rewards collected (counter)", lido.getTotalELRewardsCollected(), 18);
        emit log_named_uint("stopped", lido.isStopped() ? 1 : 0);
        emit log_named_uint("staking paused", lido.isStakingPaused() ? 1 : 0);
        emit log_named_uint("canDeposit", lido.canDeposit() ? 1 : 0);
        (, bool limSet, uint256 cur, uint256 max, uint256 growth, uint256 prev, uint256 prevBlock) = lido.getStakeLimitFullInfo();
        emit log_named_uint("stake limit set", limSet ? 1 : 0);
        emit log_named_decimal_uint("current stake limit", cur, 18);
        emit log_named_decimal_uint("max stake limit", max, 18);
        emit log_named_uint("maxStakeLimitGrowthBlocks", growth);
        emit log_named_decimal_uint("prevStakeLimit", prev, 18);
        emit log_named_uint("prevStakeBlockNumber", prevBlock);
        (uint256 clVal, uint256 clPend, uint256 depSince, uint256 depFor) = lido.getBalanceStats();
        emit log_named_decimal_uint("clValidatorsBalance (wei)", clVal, 18);
        emit log_named_decimal_uint("clPendingBalance (wei)", clPend, 18);
        emit log_named_decimal_uint("depositedSinceLastReport", depSince, 18);
        emit log_named_decimal_uint("depositedForCurrentReport", depFor, 18);

        emit log_string("--- Withdrawal queue ---");
        emit log_named_uint("lastRequestId", wq.getLastRequestId());
        emit log_named_uint("lastFinalizedRequestId", wq.getLastFinalizedRequestId());
        emit log_named_uint("unfinalizedRequestNumber", wq.unfinalizedRequestNumber());
        emit log_named_decimal_uint("unfinalizedStETH", wq.unfinalizedStETH(), 18);
        emit log_named_decimal_uint("lockedEtherAmount", wq.getLockedEtherAmount(), 18);
        emit log_named_decimal_uint("WQ contract ETH balance", WQ.balance, 18);
        emit log_named_uint("lastCheckpointIndex", wq.getLastCheckpointIndex());
        emit log_named_uint("paused", wq.isPaused() ? 1 : 0);
        emit log_named_uint("bunker mode", wq.isBunkerModeActive() ? 1 : 0);
        emit log_named_uint("bunkerModeSinceTimestamp", wq.bunkerModeSinceTimestamp());

        emit log_string("--- Oracle cadence ---");
        (uint256 refSlot, uint256 refSlotTs) = oracle.getCurrentFrame();
        uint256 lastProcessingRefSlot = oracle.getLastProcessingRefSlot();
        uint256 frameLengthSlots = refSlot > lastProcessingRefSlot ? refSlot - lastProcessingRefSlot : 0;
        emit log_named_uint("current frame refSlot", refSlot);
        emit log_named_uint("current frame refSlot timestamp", refSlotTs);
        emit log_named_uint("seconds since refSlot timestamp", block.timestamp - refSlotTs);
        emit log_named_uint("frame length (slots) = refSlot - lastProcessingRefSlot", frameLengthSlots);
        emit log_named_uint("last processing refSlot", lastProcessingRefSlot);

        emit log_string("--- Vaults / Burner ---");
        emit log_named_decimal_uint("WithdrawalVault ETH balance", WITHDRAWAL_VAULT.balance, 18);
        emit log_named_decimal_uint("ELRewardsVault ETH balance", EL_REWARDS_VAULT.balance, 18);
        (uint256 cover, uint256 nonCover) = IBurnerViews(BURNER).getSharesRequestedToBurn();
        emit log_named_decimal_uint("burner cover shares requested", cover, 18);
        emit log_named_decimal_uint("burner nonCover shares requested", nonCover, 18);
        emit log_named_decimal_uint("burner excess stETH", IBurnerViews(BURNER).getExcessStETH(), 18);

        emit log_string("--- Staking router / DSM ---");
        emit log_named_uint("SR staking modules count", ISRViews(STAKING_ROUTER).getStakingModulesCount());
        emit log_named_uint("SR totalFee (1e4)", ISRViews(STAKING_ROUTER).getTotalFeeE4Precision());
        emit log_named_uint("SR maxTopUpPerBlockGwei", ISRViews(STAKING_ROUTER).getMaxTopUpPerBlockGwei());
        emit log_named_uint("DSM deposits paused", IDSMViews(DSM).isDepositsPaused() ? 1 : 0);
        emit log_named_uint("DSM guardian quorum", IDSMViews(DSM).getGuardianQuorum());
        emit log_named_uint("DSM pauseIntentValidityPeriodBlocks", IDSMViews(DSM).getPauseIntentValidityPeriodBlocks());
        emit log_named_uint("DSM lastDepositBlock", IDSMViews(DSM).getLastDepositBlock());
        emit log_named_uint("blocks since last DSM deposit", block.number - IDSMViews(DSM).getLastDepositBlock());

        bytes memory modules = ISRViews(STAKING_ROUTER).getStakingModules();
        emit log_named_uint("getStakingModules() bytes length", modules.length);
    }
}
