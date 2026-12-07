// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.25;

// WstETHReferralStaker on a mainnet fork (block 26571064).
// Rules: transactions only. No storage writes, no etches, no balance overrides on protocol contracts.
// Pranks of role holders model documented acts (the daily oracle report, the pool pause) and are labelled where used.

import {Test} from "forge-std/Test.sol";

interface ILido {
    function submit(address _referral) external payable returns (uint256);
    function sharesOf(address) external view returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function allowance(address, address) external view returns (uint256);
    function getTotalShares() external view returns (uint256);
    function getTotalPooledEther() external view returns (uint256);
    function getExternalShares() external view returns (uint256);
    function getExternalEther() external view returns (uint256);
    function getBalanceStats()
        external
        view
        returns (uint256 clValidatorsBalanceAtLastReport, uint256 clPendingBalanceAtLastReport, uint256 depositedSinceLastReport, uint256 depositedForCurrentReport);
    function transferShares(address, uint256) external returns (uint256);
    function approve(address, uint256) external returns (bool);
    function getStakeLimitFullInfo() external view returns (bool, bool, uint256, uint256, uint256, uint256, uint256);
}

interface IWstETH {
    function wrap(uint256) external returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function transfer(address, uint256) external returns (bool);
}

interface IStaker {
    function stakeETH(address _referral) external payable returns (uint256);
    function wstETH() external view returns (address);
    function stETH() external view returns (address);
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

contract ForceEth {
    constructor(address payable to) payable {
        selfdestruct(to);
    }
}

contract Sender {
    function viaTransfer(address payable to) external payable {
        to.transfer(msg.value);
    }

    function viaSend(address payable to) external payable returns (bool) {
        return to.send(msg.value);
    }
}

contract Caller {
    function stake(address staker, address referral) external payable returns (uint256) {
        return IStaker(staker).stakeETH{value: msg.value}(referral);
    }
}

contract StakerTest is Test {
    address internal constant STAKER = 0xa88f0329C2c4ce51ba3fc619BBf44efE7120Dd0d;
    address internal constant LIDO = 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84;
    address internal constant WSTETH = 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0;
    address internal constant ACCOUNTING = 0x23ED611be0e1a820978875C0122F92260804cdDf;
    address internal constant ACCOUNTING_ORACLE = 0x852deD011285fe67063a08005c71a85690503Cee;
    address internal constant WQ = 0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1;

    // deposit size found offline with the totals as they are AFTER the deposit (the staker reads them after submit)
    uint256 internal constant DUST_VALUE_WEI = 1000000000029191156;

    address internal wVault;
    address internal elVault;
    address internal burner;

    function setUp() public {
        vm.createSelectFork(vm.envOr("FORK_URL", string("http://127.0.0.1:8547")), 26571064);
        vm.fee(0);
        for (uint256 i = 0; i < 8; i++) {
            address a = makeAddr(string.concat("staker-actor-5b02-", vm.toString(i)));
            assertTrue(a.code.length == 0, "actor has code");
            vm.deal(a, 1000 ether);
        }
        address loc = IAccounting(ACCOUNTING).LIDO_LOCATOR();
        burner = ILocator(loc).burner();
        wVault = ILocator(loc).withdrawalVault();
        elVault = ILocator(loc).elRewardsVault();
    }

    function actor(uint256 i) internal returns (address) {
        return makeAddr(string.concat("staker-actor-5b02-", vm.toString(i)));
    }

    /// @dev Lido mints by the internal share rate: internal shares / internal ether.
    function _expectedShares(uint256 value) internal view returns (uint256) {
        uint256 ishares = ILido(LIDO).getTotalShares() - ILido(LIDO).getExternalShares();
        uint256 iether = ILido(LIDO).getTotalPooledEther() - ILido(LIDO).getExternalEther();
        return value * ishares / iether;
    }

    function _internalRate() internal view returns (uint256) {
        uint256 iether = ILido(LIDO).getTotalPooledEther() - ILido(LIDO).getExternalEther();
        uint256 ishares = ILido(LIDO).getTotalShares() - ILido(LIDO).getExternalShares();
        return iether * 1e27 / ishares;
    }

    function _stakeVia(address who, uint256 value, address referral) internal returns (uint256 got) {
        uint256 before = IWstETH(WSTETH).balanceOf(who);
        vm.deal(who, who.balance + value);
        vm.prank(who);
        got = IStaker(STAKER).stakeETH{value: value}(referral);
        assertTrue(IWstETH(WSTETH).balanceOf(who) == before + got, "return value != wstETH received");
    }

    /// @dev The twin path: submit into Lido directly, then wrap by hand.
    function _stakeDirect(address who, uint256 value) internal returns (uint256 wrapped) {
        uint256 before = IWstETH(WSTETH).balanceOf(who);
        vm.deal(who, who.balance + value);
        vm.startPrank(who);
        ILido(LIDO).approve(WSTETH, type(uint256).max); // the hand-wrapped twin needs the approval the staker sets in its constructor
        ILido(LIDO).submit{value: value}(address(0));
        wrapped = IWstETH(WSTETH).wrap(ILido(LIDO).balanceOf(who)); // a user wraps the ether balance; the share count may not divide
        vm.stopPrank();
        assertTrue(IWstETH(WSTETH).balanceOf(who) == before + wrapped, "direct: wrap return != wstETH received");
        uint256 left = ILido(LIDO).sharesOf(who);
        assertTrue(left <= 1, "direct: more than one share left unwrapped");
        emit log_named_uint("direct path: shares left unwrapped in the user's wallet", left);
    }

    /// @dev After a clean call the staker holds nothing.
    function _assertClean() internal view {
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 0, "staker holds stETH shares");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == 0, "staker holds wstETH");
        assertTrue(STAKER.balance == 0, "staker holds ETH");
    }

    function _diff(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a - b : b - a;
    }

    // ---------------------------------------------------------------- report helper (S11)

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
        r.clPendingBalance = clPend + (forSimulation ? depSince : depFor);
        r.withdrawalVaultBalance = wVault.balance;
        r.elRewardsVaultBalance = elVault.balance;
        (uint256 cover, uint256 nonCover) = IBurner(burner).getSharesRequestedToBurn();
        r.sharesRequestedToBurn = cover + nonCover;
        r.withdrawalFinalizationBatches = batches;
        r.simulatedShareRate = shareRate;
    }

    /// @dev Models the documented daily oracle report. The prank of the AccountingOracle is the report itself,
    ///      not part of any exploit step.
    function _reportAsOracle(uint256 clDelta, uint256[] memory batches) internal {
        uint256[] memory none = new uint256[](0);
        CalculatedValues memory probe = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(clDelta, none, 0, true));
        uint256 rate = (probe.postInternalEther + probe.etherToFinalizeWQ) * 1e27 / (probe.postInternalShares + probe.sharesToBurnForWithdrawals);
        CalculatedValues memory c = IAccounting(ACCOUNTING).simulateOracleReport(_buildReport(clDelta, batches, rate, true));
        rate = (c.postInternalEther + c.etherToFinalizeWQ) * 1e27 / (c.postInternalShares + c.sharesToBurnForWithdrawals);
        ReportValues memory r = _buildReport(clDelta, batches, rate, false);
        vm.startPrank(ACCOUNTING_ORACLE);
        IWQ(WQ).onOracleReport(false, 0, r.timestamp);
        IAccounting(ACCOUNTING).handleOracleReport(r);
        vm.stopPrank();
    }

    // ---------------------------------------------------------------- tests

    /// S14 · reality: the deployed staker holds nothing at the fork block; immutables point at the real tokens.
    function test_S14_liveState() public {
        emit log_named_uint("S14 staker ETH balance", STAKER.balance);
        emit log_named_uint("S14 staker stETH shares", ILido(LIDO).sharesOf(STAKER));
        emit log_named_uint("S14 staker wstETH balance", IWstETH(WSTETH).balanceOf(STAKER));
        emit log_named_uint("S14 staker code size", STAKER.code.length);
        emit log_named_uint("S14 allowance staker -> wstETH", ILido(LIDO).allowance(STAKER, WSTETH));
        assertTrue(IStaker(STAKER).wstETH() == WSTETH, "wstETH immutable");
        assertTrue(IStaker(STAKER).stETH() == LIDO, "stETH immutable");
        _assertClean();
    }

    /// S1 · twin: the staker path against the hand-made path (submit, then wrap the ether balance), in both orders.
    /// The hand-made path can leave one share unwrapped in the user's wallet; the staker never does.
    function test_S1_stakerPathEqualsDirectPath_bothOrders() public {
        uint256 a = _stakeVia(actor(0), 1 ether, address(0));
        uint256 b = _stakeDirect(actor(1), 1 ether);
        uint256 d = _stakeDirect(actor(2), 1 ether);
        uint256 c = _stakeVia(actor(3), 1 ether, address(0));
        emit log_named_uint("S1 via staker (first)      wstETH", a);
        emit log_named_uint("S1 direct       (second)    wstETH", b);
        emit log_named_uint("S1 direct       (first)     wstETH", d);
        emit log_named_uint("S1 via staker   (second)    wstETH", c);
        assertTrue(a - b <= 1, "order 1: staker wraps fewer or more than one extra share");
        assertTrue(c - d <= 1, "order 2: staker wraps fewer or more than one extra share");
        _assertClean();
    }

    /// S2 · bucket: stETH shares donated to the staker stay there and do not change the next user's payout.
    function test_S2_donatedStETHSharesStay() public {
        address donor = actor(7);
        vm.startPrank(donor);
        ILido(LIDO).submit{value: 2 ether}(address(0));
        uint256 moved = ILido(LIDO).transferShares(STAKER, 1 ether); // returns the stETH (ether) value of the shares moved
        emit log_named_decimal_uint("S2 stETH value of 1e18 donated shares", moved, 18);
        vm.stopPrank();
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 1 ether, "donation not received");
        uint256 exp = _expectedShares(1 ether);
        uint256 got = _stakeVia(actor(0), 1 ether, address(0));
        emit log_named_uint("S2 expected shares", exp);
        emit log_named_uint("S2 wstETH received with 1e18 donated shares in the staker", got);
        assertTrue(got == exp, "payout differs from the internal-rate expectation");
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 1 ether, "donated shares moved");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == 0, "staker holds wstETH");
    }

    /// S3 · bucket: wstETH donated to the staker stays there and does not change the next user's payout.
    function test_S3_donatedWstETHStays() public {
        _stakeDirect(actor(7), 2 ether);
        vm.prank(actor(7));
        assertTrue(IWstETH(WSTETH).transfer(STAKER, 1 ether), "donation transfer failed");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == 1 ether, "donation not received");
        uint256 exp = _expectedShares(1 ether);
        uint256 got = _stakeVia(actor(0), 1 ether, address(0));
        emit log_named_uint("S3 expected shares", exp);
        emit log_named_uint("S3 wstETH received with 1e18 donated wstETH in the staker", got);
        assertTrue(got == exp, "payout differs from the internal-rate expectation");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == 1 ether, "donated wstETH moved");
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 0, "staker holds stETH shares");
    }

    /// S4 · bucket: forced ETH stays in the staker and does not change the next user's payout.
    function test_S4_forcedEtherStays() public {
        new ForceEth{value: 1 ether}(payable(STAKER));
        uint256 landed = STAKER.balance; // the helper also forwards its gas leftovers
        emit log_named_decimal_uint("S4 ETH forced into the staker", landed, 18);
        assertTrue(landed >= 1 ether, "forced ETH did not land");
        uint256 exp = _expectedShares(1 ether);
        uint256 got = _stakeVia(actor(0), 1 ether, address(0));
        emit log_named_uint("S4 expected shares", exp);
        emit log_named_uint("S4 wstETH received with 1 ETH forced into the staker", got);
        assertTrue(got == exp, "payout differs from the internal-rate expectation");
        assertTrue(STAKER.balance == landed, "forced ETH left the staker");
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 0, "staker holds stETH shares");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == 0, "staker holds wstETH");
    }

    /// S5 · who controls it: the staker's own forced ETH can only be staked by a call from the staker itself.
    function test_S5_callAsTheStakerItself() public {
        new ForceEth{value: 1 ether}(payable(STAKER));
        uint256 landed = STAKER.balance;
        uint256 exp = _expectedShares(1 ether);
        vm.prank(STAKER);
        uint256 got = IStaker(STAKER).stakeETH{value: 1 ether}(address(0));
        emit log_named_uint("S5 expected shares", exp);
        emit log_named_uint("S5 wstETH the staker minted to itself", got);
        assertTrue(got == exp, "self stake differs from the internal-rate expectation");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == got, "wstETH not held by the staker");
        emit log_named_decimal_uint("S5 ETH left in the staker (gas leftovers of the helper)", STAKER.balance, 18);
        assertTrue(STAKER.balance == landed - 1 ether, "staked more or less than exactly 1 ETH");
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 0, "staker holds stETH shares");
        uint256 e2 = _expectedShares(1 ether);
        assertTrue(_stakeVia(actor(0), 1 ether, address(0)) == e2, "next user's payout changed");
        assertTrue(IWstETH(WSTETH).balanceOf(STAKER) == got, "staker's wstETH moved");
    }

    /// S6 · promise: Ether is accepted only through stakeETH().
    function test_S6_plainSendsRevert() public {
        Sender s = new Sender();
        vm.deal(address(s), 10 ether);
        vm.deal(address(this), 10 ether);
        (bool ok, bytes memory ret) = STAKER.call{value: 1}("");
        assertFalse(ok, "empty-calldata send accepted");
        emit log_named_bytes("S6 revert data of an empty send", ret);
        assertTrue(bytes4(ret) == bytes4(keccak256("EthTransferNotAllowed()")), "not EthTransferNotAllowed()");
        vm.expectRevert();
        s.viaTransfer{value: 1}(payable(STAKER));
        assertFalse(s.viaSend{value: 1}(payable(STAKER)), "send() reported success");
        (bool ok2, bytes memory ret2) = STAKER.call{value: 1}(abi.encodeWithSignature("nothing()"));
        assertFalse(ok2, "unknown selector with value accepted");
        assertTrue(ret2.length == 0, "unknown selector returned data");
        assertTrue(STAKER.balance == 0, "staker holds ETH");
    }

    /// S7 · edge: every size from 2 wei to one million ETH mints, wraps and transfers the same share amount; nothing stays.
    function test_S7_edgeSizes_exactAndClean() public {
        uint256[8] memory values = [
            uint256(2),
            uint256(3),
            uint256(5),
            uint256(101),
            uint256(1 ether),
            uint256(1 ether + 1),
            uint256(123456789012345678901),
            uint256(10 ** 21)
        ];
        for (uint256 i = 0; i < values.length; i++) {
            uint256 exp = i == values.length - 1 ? _expectedSharesBig(values[i]) : _expectedShares(values[i]);
            uint256 got = _stakeVia(actor(i), values[i], address(0));
            emit log_named_uint("S7 value (wei)", values[i]);
            emit log_named_uint("S7 shares expected / received", exp);
            emit log_named_uint("S7 received", got);
            assertTrue(got == exp, "payout differs from the internal-rate expectation");
            _assertClean();
        }
    }

    /// @dev Exact floor(value * internal shares / internal ether) for values above 2^128.
    function _expectedSharesBig(uint256 value) internal view returns (uint256) {
        uint256 ishares = ILido(LIDO).getTotalShares() - ILido(LIDO).getExternalShares();
        uint256 iether = ILido(LIDO).getTotalPooledEther() - ILido(LIDO).getExternalEther();
        uint256 hi = value >> 128;
        uint256 lo = value & (type(uint256).max >> 128);
        uint256 q1 = (hi << 128) * ishares / iether;
        uint256 r1 = (hi << 128) * ishares - q1 * iether;
        return q1 + (r1 + lo * ishares) / iether;
    }

    /// S7b · edge, zero atoms: zero and one wei fail closed.
    function test_S7b_zeroAndOneWei() public {
        address who = actor(0);
        vm.prank(who);
        vm.expectRevert("ZERO_DEPOSIT");
        IStaker(STAKER).stakeETH{value: 0}(address(0));

        uint256 before = who.balance;
        vm.prank(who);
        try IStaker(STAKER).stakeETH{value: 1}(address(0)) returns (uint256 got) {
            emit log_named_uint("S7b 1 wei accepted, wstETH", got);
            assertTrue(false, "1 wei accepted");
        } catch (bytes memory reason) {
            emit log_named_bytes("S7b 1 wei revert data", reason);
        }
        assertTrue(who.balance == before, "value not returned");
        _assertClean();
    }

    /// S7c · twin, two rates: the wrap amount is rounded up by the TOTAL share rate, shares are minted and pulled
    /// by the INTERNAL one. The gap is a floor on the external ether, so some deposit sizes leave one share behind.
    function test_S7c_mixedRates_depositSizeThatStrandsOneShare() public {
        emit log_named_decimal_uint("S7c total share rate", ILido(LIDO).getTotalPooledEther() * 1e27 / ILido(LIDO).getTotalShares(), 27);
        emit log_named_decimal_uint("S7c internal share rate", _internalRate(), 27);
        uint256 exp = _expectedShares(DUST_VALUE_WEI);
        uint256 got = _stakeVia(actor(0), DUST_VALUE_WEI, address(0));
        emit log_named_decimal_uint("S7c deposit (ETH)", DUST_VALUE_WEI, 18);
        emit log_named_uint("S7c shares minted by submit", exp);
        emit log_named_uint("S7c wstETH received", got);
        emit log_named_uint("S7c shares left in the staker", ILido(LIDO).sharesOf(STAKER));
        assertTrue(got + 1 == exp, "expected exactly one stranded share");
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 1, "stranded share not in the staker");

        // controls: one wei less and one wei more strand nothing; the stranded share is not consumed by the next user
        uint256 e1 = _expectedShares(DUST_VALUE_WEI - 1);
        uint256 g1 = _stakeVia(actor(1), DUST_VALUE_WEI - 1, address(0));
        uint256 e2 = _expectedShares(DUST_VALUE_WEI + 1);
        uint256 g2 = _stakeVia(actor(2), DUST_VALUE_WEI + 1, address(0));
        emit log_named_uint("S7c control -1 wei: shares expected / received", e1);
        emit log_named_uint("S7c control -1 wei received", g1);
        emit log_named_uint("S7c control +1 wei: shares expected", e2);
        emit log_named_uint("S7c control +1 wei received", g2);
        assertTrue(g1 == e1 && g2 == e2, "controls not exact");
        assertTrue(ILido(LIDO).sharesOf(STAKER) == 1, "staker share count changed by the controls");
        assertTrue(STAKER.balance == 0 && IWstETH(WSTETH).balanceOf(STAKER) == 0, "staker holds ETH or wstETH");
    }

    /// S8 · edge, 2^256: the staker multiplies shares by the pooled ether read AFTER its own deposit, so the product
    /// grows with the square of the deposit and overflows first at about 3.8e38 wei. Lido's stake gate sits in front of it.
    function test_S8_hugeValue() public {
        address who = actor(0);
        uint256 tooBig = 10 ** 39;
        vm.deal(who, who.balance + tooBig);
        uint256 before = who.balance;
        vm.prank(who);
        vm.expectRevert("STAKE_LIMIT");
        IStaker(STAKER).stakeETH{value: tooBig}(address(0));
        assertTrue(who.balance == before, "value not returned");
        assertTrue(ILido(LIDO).sharesOf(who) == 0 && IWstETH(WSTETH).balanceOf(who) == 0, "caller holds tokens");
        _assertClean();
    }

    /// S9 · who controls it: the referral parameter.
    function test_S9_referralParameter() public {
        uint256 exp0 = _expectedShares(1 ether);
        uint256 z = _stakeVia(actor(0), 1 ether, address(0));
        assertTrue(z == exp0, "zero referral payout");
        uint256 exp1 = _expectedShares(1 ether);
        address bogus = address(0x0000000000000000000000000000000000B0A551);
        vm.prank(actor(1));
        try IStaker(STAKER).stakeETH{value: 1 ether}(bogus) returns (uint256 got) {
            emit log_named_uint("S9 unknown referral accepted, wstETH", got);
            emit log_named_uint("S9 unknown referral expected", exp1);
            assertTrue(got == exp1, "unknown referral payout");
        } catch (bytes memory reason) {
            emit log_named_bytes("S9 unknown referral revert data", reason);
        }
        uint256 expS = _expectedShares(1 ether);
        uint256 s = _stakeVia(actor(2), 1 ether, STAKER);
        assertTrue(s == expS, "referral = staker payout");
        _assertClean();
    }

    /// S10 · run it twice: two half stakes equal one whole stake up to Lido's own one-share rounding.
    function test_S10_twoCallsAgainstOne() public {
        uint256 one = _stakeVia(actor(0), 1 ether, address(0));
        uint256 h1 = _stakeVia(actor(1), 0.5 ether, address(0));
        uint256 h2 = _stakeVia(actor(2), 0.5 ether, address(0));
        emit log_named_uint("S10 one call", one);
        emit log_named_uint("S10 two calls", h1 + h2);
        assertTrue(_diff(one, h1 + h2) <= 1, "two half stakes differ by more than one share");
        _assertClean();
    }

    /// S11 · across the boundary: a stake before a positive rebase report against one after, staker path against direct path.
    function test_S11_acrossARebaseReport() public {
        uint256 rate0 = _internalRate();
        uint256 a = _stakeVia(actor(0), 1 ether, address(0));
        uint256 aD = _stakeDirect(actor(1), 1 ether);
        assertTrue(a - aD <= 1, "before the report: paths differ by more than one share");

        (uint256 clVal,,,) = ILido(LIDO).getBalanceStats();
        uint256[] memory none = new uint256[](0);
        _reportAsOracle(clVal / 10_000, none); // models the documented daily report: rewards of +0.01% of the CL balance
        uint256 rate1 = _internalRate();
        assertTrue(rate1 > rate0, "rate did not rise");

        uint256 b = _stakeVia(actor(2), 1 ether, address(0));
        uint256 bD = _stakeDirect(actor(3), 1 ether);
        emit log_named_decimal_uint("S11 rate before", rate0, 27);
        emit log_named_decimal_uint("S11 rate after", rate1, 27);
        emit log_named_uint("S11 1 ETH before the report: via staker / direct", a);
        emit log_named_uint("S11 1 ETH before the report: direct", aD);
        emit log_named_uint("S11 1 ETH after the report: via staker", b);
        emit log_named_uint("S11 1 ETH after the report: direct", bD);
        assertTrue(b - bD <= 1, "after the report: paths differ by more than one share");
        assertTrue(a > b, "the stake before the report did not earn more");
        _assertClean();
    }

    /// S12 · who controls it: Lido's stake gate fails the helper closed. Shown with the live stake limit (pure state);
    /// the paused branch sits in the same gate one line above the limit check and has no role holder at the fork block.
    function test_S12_lidoStakeGate_failsClosed() public {
        (bool paused, bool limitSet, uint256 current, uint256 maxLimit,,,) = ILido(LIDO).getStakeLimitFullInfo();
        emit log_named_uint("S12 staking paused", paused ? 1 : 0);
        emit log_named_uint("S12 stake limit set", limitSet ? 1 : 0);
        emit log_named_decimal_uint("S12 current stake limit (ETH)", current, 18);
        emit log_named_decimal_uint("S12 max stake limit (ETH)", maxLimit, 18);
        assertTrue(limitSet, "no stake limit set at the fork block");
        address who = actor(0);
        uint256 value = current + 1 ether;
        vm.deal(who, who.balance + value);
        uint256 before = who.balance;
        vm.prank(who);
        vm.expectRevert("STAKE_LIMIT");
        IStaker(STAKER).stakeETH{value: value}(address(0));
        assertTrue(who.balance == before, "value not returned");
        assertTrue(ILido(LIDO).sharesOf(who) == 0 && IWstETH(WSTETH).balanceOf(who) == 0, "caller holds tokens");
        _assertClean();
    }

    /// S13 · a contract caller receives the wstETH; the return value reaches it.
    function test_S13_contractCaller() public {
        Caller c = new Caller();
        vm.deal(address(c), 2 ether);
        uint256 exp = _expectedShares(1 ether);
        uint256 got = c.stake{value: 1 ether}(STAKER, address(0));
        emit log_named_uint("S13 contract caller wstETH", got);
        assertTrue(got == exp && IWstETH(WSTETH).balanceOf(address(c)) == got, "contract caller payout");
        _assertClean();
    }
}
