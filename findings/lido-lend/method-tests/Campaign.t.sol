// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Position} from "@lido-lend/src/interfaces/IMorpho.sol";
import {SharesMathLib} from "@lido-lend/src/libraries/SharesMathLib.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Deterministic random campaign over the DEPLOYED stack (replaces Foundry's invariant fuzzer,
///         which this forge build cannot bound). RUN WITH `--isolate`: every protocol call is its own
///         transaction. Each step: pick a random user and a random action, execute it, then assert:
///           I1 global WETH conserved   I2 global wstETH conserved   I3 supply >= borrow
///           I4 users' position sums <= market totals   I5 vault managed <= actual core shares
///           I6 activation buckets <= collateral
///         Handlers act only as themselves; any break of I1/I2 is value created, destroyed, or moved
///         without authorization.
contract Campaign is LiveStack {
    using SharesMathLib for uint256;
    address[5] internal users;
    uint256 internal constant N = 5;
    uint256 internal rng;
    uint256 internal wethTotal0;
    uint256 internal wstTotal0;
    uint256[19] internal hits; // successful calls per action
    uint256 internal steps;
    int256[5] internal wBefore;
    uint256 internal lastValTime;
    bool internal stepWasLiquidation;
    /// @dev 1.417551758/s == the live hard borrow-rate cap (4.47%/yr), x2 margin.
    int256 internal constant RATE = 2 * 1417551758;

    function setUp() public {
        _live();
        users[0] = makeAddr("u0");
        users[1] = makeAddr("u1");
        users[2] = makeAddr("u2");
        users[3] = makeAddr("u3");
        users[4] = makeAddr("u4");
        for (uint256 i; i < N; ++i) {
            _giveWeth(users[i], 2000e18);
            _giveWstEth(users[i], 60e18);
            vm.startPrank(users[i]);
            IERC20(WETH).approve(CORE, type(uint256).max);
            IERC20(WSTETH).approve(CORE, type(uint256).max);
            IERC20(WETH).approve(VAULT, type(uint256).max);
            vm.stopPrank();
        }
        wethTotal0 = _wethInSystem();
        wstTotal0 = _wstInSystem();
    }

    function _next() internal returns (uint256) {
        rng = uint256(keccak256(abi.encodePacked(rng, block.number, steps)));
        return rng;
    }

    /// @dev Action weights: edge paths (max borrow, liquidations, fallback exits, time) are favoured.
    uint256 internal constant TOTAL_W = 120;
    function _pickAction() internal returns (uint256) {
        uint256 r = _next() % TOTAL_W;
        uint256 cum;
        uint256[19] memory w = [
            uint256(6), 6, 10, 4, 6, 6, 8, 4, 6, 6, 6, 8, 3, 8, 10, 2, 8, 6, 4
        ];
        for (uint256 a; a < 19; ++a) {
            cum += w[a];
            if (r < cum) return a;
        }
        return 13;
    }

    function _r(uint256 lo, uint256 hi) internal returns (uint256) {
        return lo + _next() % (hi - lo + 1);
    }

    function _campaign(uint256 seed, uint256 nSteps) internal {
        rng = seed;
        lastValTime = block.timestamp;
        for (steps = 0; steps < nSteps; ++steps) {
            uint256 fmp;
            assembly ("memory-safe") { fmp := mload(0x40) }
            for (uint256 i; i < N; ++i) wBefore[i] = _wealth(users[i]);
            uint256 t0 = block.timestamp;
            stepWasLiquidation = false;
            _step();
            _check();
            _checkWealth(t0);
            // The whole run is one call frame; release this step's scratch memory as a real
            // transaction boundary would (otherwise the frame hits the EVM memory limit ~2k steps in).
            assembly ("memory-safe") { mstore(0x40, fmp) }
            if (steps % 1000 == 999) console2.log("steps done", steps + 1);
        }
    }

    address internal lastActor;

    function _step() internal {
        uint256 action = _pickAction();
        address x = users[_next() % N];
        lastActor = x;
        uint256 amt;
        bool ok;
        if (action == 0) {
            amt = _r(1, 50e18);
            vm.prank(x); try core.supply(mp, amt, 0, x, "") { ok = true; } catch {}
        } else if (action == 1) {
            amt = _r(1, 20e18);
            vm.prank(x); try core.withdraw(mp, amt, 0, x, x) { ok = true; } catch {}
        } else if (action == 2) {
            amt = _r(1e18, 30e18);
            vm.prank(x); try core.supplyCollateral(mp, amt, x, "") { ok = true; } catch {}
        } else if (action == 3) {
            amt = _r(1, 30e18);
            vm.prank(x); try core.withdrawCollateral(mp, amt, x, x) { ok = true; } catch {}
        } else if (action == 4) {
            amt = _r(1, 20e18);
            vm.prank(x); try core.borrow(mp, amt, 0, x, x) { ok = true; } catch {}
        } else if (action == 5) {
            amt = _r(1, 20e18);
            vm.prank(x); try core.repay(mp, amt, 0, x, "") { ok = true; } catch {}
        } else if (action == 6) {
            address y = users[_next() % N];
            if (_pos(y).collateral == 0) return;
            amt = _r(1, _pos(y).collateral);
            vm.prank(x); try core.liquidate(mp, y, amt, 0, "") { ok = true; stepWasLiquidation = true; } catch {}
        } else if (action == 14) {
            // borrow up to controller capacity: pushes the position onto the 98% line
            (uint256 cap, uint256 debt) = _capacity(x);
            if (cap <= debt + 2) return;
            amt = cap - debt - 1;
            vm.prank(x); try core.borrow(mp, amt, 0, x, x) { ok = true; } catch {}
        } else if (action == 15) {
            // withdraw collateral down toward the health limit
            uint256 c = _pos(x).collateral;
            if (c == 0) return;
            uint256[5] memory fr = [uint256(1e18), 9e17, 5e17, 25e16, 1e17];
            for (uint256 k; k < 5 && !ok; ++k) {
                amt = c * fr[k] / 1e18;
                if (amt == 0) continue;
                vm.prank(x);
                try core.withdrawCollateral(mp, amt, x, x) { ok = true; } catch {}
            }
        } else if (action == 16) {
            // seize ALL collateral (the bad-debt branch fires if debt remains)
            address y = users[_next() % N];
            uint256 c = _pos(y).collateral;
            if (c == 0) return;
            vm.prank(x); try core.liquidate(mp, y, c, 0, "") { ok = true; stepWasLiquidation = true; } catch {}
        } else if (action == 17) {
            // repay ALL debt shares
            address y = users[_next() % N];
            uint256 sh = _pos(y).borrowShares;
            if (sh == 0) return;
            vm.prank(x); try core.liquidate(mp, y, 0, sh, "") { ok = true; stepWasLiquidation = true; } catch {}
        } else if (action == 7) {
            uint256 sh = _pos(x).borrowShares;
            if (sh == 0) return;
            sh = _r(1, sh);
            vm.prank(x); try core.settle(mp, sh, x, x, x) { ok = true; } catch {}
        } else if (action == 8) {
            vm.prank(x); try core.accrueInterest(mp) { ok = true; } catch {}
        } else if (action == 9) {
            amt = _r(1, 30e18);
            vm.prank(x); try vault.deposit(amt, x) { ok = true; } catch {}
        } else if (action == 10) {
            uint256 bal = vault.balanceOf(x);
            if (bal == 0) return;
            amt = _r(1, bal);
            vm.prank(x); try vault.redeem(amt, x, x) { ok = true; } catch {}
        } else if (action == 11) {
            uint256 bal = vault.balanceOf(x);
            if (bal == 0) return;
            amt = _r(1, bal);
            vm.prank(x); try vault.fallbackExit(amt, x, x, 0) { ok = true; } catch {}
        } else if (action == 12) {
            uint256 l = _r(0, 0.99e18);
            vm.prank(x); try ctl.setSettlementLtv(l) { ok = true; } catch {}
        } else if (action == 13) {
            vm.warp(block.timestamp + _r(1, 6 hours));
            ok = true;
        } else {
            // faucet so the campaign does not run out of collateral/liquidity; baselines follow the inflow
            // `deal` SETS a balance, so add explicitly and reconcile the baselines to the measured delta.
            uint256 w0 = IERC20(WETH).balanceOf(x);
            uint256 s0 = IERC20(WSTETH).balanceOf(x);
            _giveWeth(x, x.balance + 300e18);
            _giveWstEth(x, s0 + 20e18);
            wethTotal0 += IERC20(WETH).balanceOf(x) - w0;
            wstTotal0 += IERC20(WSTETH).balanceOf(x) - s0;
            ok = true;
        }
        require(action < 19, "action index");
        if (ok) hits[action]++;
    }

    /// @dev Per-user wealth in loan wei: tokens + supply claim + vault shares + collateral - debt, at oracle.
    function _wealth(address who) internal view returns (int256) {
        (uint256 sa, uint256 ss, uint256 ba, uint256 bs,) = _mkt();
        Position memory p = _pos(who);
        uint256 price = _price();
        int256 w = int256(IERC20(WETH).balanceOf(who));
        w += int256(Math.mulDiv(IERC20(WSTETH).balanceOf(who) + p.collateral, price, 1e36));
        w += int256(uint256(p.supplyShares).toAssetsDown(sa, ss));
        w += int256(vault.previewRedeem(vault.balanceOf(who)));
        w -= int256(uint256(p.borrowShares).toAssetsUp(ba, bs));
        return w;
    }

    /// @dev I7: value only moves to/from a user through that user's own action. A non-actor's wealth may
    ///      move only by accrued interest; an actor's may not fall beyond interest on their own debt plus
    ///      exit rounding. A successful liquidation may socialise bad debt, so it is exempt from the
    ///      non-actor side (I1/I2 still hold there).
    function _checkWealth(uint256 t0) internal view {
        uint256 elapsed = block.timestamp > t0 ? block.timestamp - t0 : 0;
        uint256 lastT = t0 > lastValTime ? t0 - lastValTime : 0;
        uint256 span = elapsed > lastT ? elapsed : lastT;
        for (uint256 i; i < N; ++i) {
            address who = users[i];
            int256 d = _wealth(who) - wBefore[i];
            Position memory p = _pos(who);
            (uint256 sa, uint256 ss, uint256 ba, uint256 bs,) = _mkt();
            int256 claims = int256(uint256(p.supplyShares).toAssetsDown(sa, ss) + uint256(p.borrowShares).toAssetsUp(ba, bs)
                + vault.previewRedeem(vault.balanceOf(who)));
            int256 tol = claims * RATE * int256(span) / 1e18 + 3000;
            if (who == lastActor) {
                require(d >= -tol, "I7 actor lost value beyond interest+rounding");
            } else if (!(stepWasLiquidation && d < 0)) {
                require(d >= -tol && d <= tol, "I7 non-actor wealth moved beyond interest");
            }
        }
    }

    function _capacity(address who) internal view returns (uint256 cap, uint256 debt) {
        (bool ok, bytes memory d) =
            CONTROLLER.staticcall(abi.encodeWithSelector(bytes4(keccak256("positionOf(address)")), who));
        require(ok);
        Pos memory p = abi.decode(d, (Pos));
        cap = Math.mulDiv(Math.mulDiv(p.active, _price(), 1e36), mp.lltv, 1e18);
        debt = p.debtAssets;
    }

    function _price() internal view returns (uint256) {
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        require(ok);
        return abi.decode(d, (uint256));
    }

    function _check() internal view {
        require(_wethInSystem() == wethTotal0, "I1 WETH not conserved");
        require(_wstInSystem() == wstTotal0, "I2 wstETH not conserved");
        (uint256 sa, uint256 ss, uint256 ba, uint256 bs,) = _mkt();
        require(sa >= ba, "I3 supply < borrow");
        uint256 sup; uint256 bor; uint256 col;
        for (uint256 i; i < N; ++i) {
            Position memory p = _pos(users[i]);
            sup += p.supplyShares; bor += p.borrowShares; col += p.collateral;
        }
        require(sup + _pos(VAULT).supplyShares <= ss, "I4 supply shares");
        require(bor <= bs, "I4 borrow shares");
        require(col <= IERC20(WSTETH).balanceOf(CORE), "I4 collateral");
        require(_managed() <= _pos(VAULT).supplyShares, "I5 vault backing");
        for (uint256 i; i < N; ++i) {
            Pos memory p = _ctrlPos(users[i]);
            require(p.dust + p.activating <= uint256(_pos(users[i]).collateral), "I6 activation buckets");
        }
    }

    function test_campaign_seed1() public {
        _campaign(1, 8000);
        _report();
    }

    function test_campaign_seed2() public {
        _campaign(2, 8000);
        _report();
    }

    function test_campaign_seed3() public {
        _campaign(3, 8000);
        _report();
    }

    function test_campaign_seed4() public {
        _campaign(4, 8000);
        _report();
    }

    function _report() internal view {
        console2.log("steps", steps);
        for (uint256 i; i < 19; ++i) console2.log("  ok calls, action", i, hits[i]);
        (uint256 sa,, uint256 ba,,) = _mkt();
        console2.log("end: supplyAssets", sa);
        console2.log("end: borrowAssets", ba);
        console2.log("end: vault managed  ", _managed());
    }

    function _wethInSystem() internal view returns (uint256 s) {
        for (uint256 i; i < N; ++i) s += IERC20(WETH).balanceOf(users[i]);
        s += IERC20(WETH).balanceOf(CORE);
        s += IERC20(WETH).balanceOf(VAULT);
    }

    function _wstInSystem() internal view returns (uint256 s) {
        for (uint256 i; i < N; ++i) s += IERC20(WSTETH).balanceOf(users[i]);
        s += IERC20(WSTETH).balanceOf(CORE);
    }

    function _managed() internal view returns (uint256) {
        (bool ok, bytes memory d) = VAULT.staticcall(abi.encodeWithSignature("managedSupplyShares()"));
        require(ok);
        return abi.decode(d, (uint256));
    }

    struct Pos {
        uint256 active;
        uint256 activating;
        uint256 dust;
        uint256 unlockTime;
        uint256 flagCount;
        bool banned;
        uint256 debtAssets;
        uint256 settlementLtv;
        bool isNextToSettle;
        uint256 personalSliceAssets;
        uint256 queueRootSliceAssets;
    }

    function _ctrlPos(address who) internal view returns (Pos memory) {
        (bool ok, bytes memory d) =
            CONTROLLER.staticcall(abi.encodeWithSelector(bytes4(keccak256("positionOf(address)")), who));
        require(ok);
        return abi.decode(d, (Pos));
    }
}
