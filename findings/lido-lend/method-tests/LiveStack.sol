// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

/// @notice Lean fork harness bound directly to the DEPLOYED Lido Lend stack (PIN.md addresses).
///         Fork of mainnet only; transactions only; no state overrides on protocol contracts.
///         (Actor token balances are funded by dealing, which models owning the tokens.)
import {Test, console2} from "forge-std/Test.sol";

import {ILidoLend} from "@lido-lend/src/interfaces/ILidoLend.sol";
import {IMorpho} from "@lido-lend/src/interfaces/IMorpho.sol";
import {Id, MarketParams, Position} from "@lido-lend/src/interfaces/IMorpho.sol";
import {MarketParamsLib} from "@lido-lend/src/libraries/MarketParamsLib.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ILidoLendMarketController} from "../../src/interfaces/ILidoLendMarketController.sol";
import {ILidoLendERC4626} from "../../src/interfaces/ILidoLendERC4626.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";
import {IGuardianSignals} from "../../src/interfaces/IGuardianSignals.sol";

interface IWETH {
    function deposit() external payable;
    function withdraw(uint256) external;
}

interface IWstETH {
    function wrap(uint256) external returns (uint256);
    function getStETHByWstETH(uint256) external view returns (uint256);
}

abstract contract LiveStack is Test {
    using MarketParamsLib for MarketParams;
    // --- PIN.md (deployed mainnet) ---
    address internal constant CORE = 0x026a770badc7126c7252Ef8d407E5b9C56147491;
    address internal constant IRM_ROUTER = 0x81B7cC9523B30429110282d90db2fa90ff443d91;
    address internal constant CONTROLLER = 0xCF1B266d320CA9c0d4e13eF2C46465962F040e88;
    address internal constant VAULT = 0xd8765FA896be3D30A49B9a7d95453E34E2c7A056;
    address internal constant GUARDIANS = 0xc8a8CBBF4c55980F85332fD8470DF0fC52d690aC;
    address internal constant ORACLE = 0x20a078F9940dC05C46De4153D1bCbd54D2b5b151;
    address internal constant VAULT_ADAPTER = 0xb1A64663B5390Ecf1a582df7e19d0a6753d1B84A;
    address internal constant BUNDLER = 0x0056b888E90a1b783311351B54B782dE5de61e87;
    address internal constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address internal constant WSTETH = 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0;
    bytes32 internal constant MARKET_ID = 0xe4af8961b4e5a779b85d8c461be1007e4b78a7933976e0a5f23121682020de29;

    ILidoLend internal core;
    IMorpho internal mc;
    ILidoLendMarketController internal ctl;
    ILidoLendERC4626 internal vault;
    MarketParams internal mp;

    address internal alice; // lender
    address internal bob; // borrower
    address internal mallory; // attacker

    function _live() internal {
        core = ILidoLend(CORE);
        mc = IMorpho(CORE);
        ctl = ILidoLendMarketController(CONTROLLER);
        vault = ILidoLendERC4626(VAULT);
        mp = core.idToMarketParams(Id.wrap(MARKET_ID));
        require(mc.market(Id.wrap(MARKET_ID)).lastUpdate != 0, "market not created");
        require(Id.unwrap(mp.id()) == MARKET_ID, "market id mismatch");
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        mallory = makeAddr("mallory");
    }

    /// @dev Give an actor WETH by modelling a wrap (txs only).
    function _giveWeth(address to, uint256 amt) internal {
        vm.deal(to, amt);
        vm.prank(to);
        IWETH(WETH).deposit{value: amt}();
    }

    /// @dev Give an actor wstETH: wrap ETH via Lido's stETH path on the fork (deal stETH-equivalent by
    ///      wrapping after obtaining stETH through the WETH->stETH route is not permissionless; deal instead).
    function _giveWstEth(address to, uint256 amt) internal {
        deal(WSTETH, to, amt);
    }

    function _weth(uint256 n) internal pure returns (uint256) {
        return n * 1e18;
    }

    function _pos(address a) internal view returns (Position memory) {
        return mc.position(Id.wrap(MARKET_ID), a);
    }

    function _mkt() internal view returns (uint256, uint256, uint256, uint256, uint256) {
        return (
            mc.market(Id.wrap(MARKET_ID)).totalSupplyAssets,
            mc.market(Id.wrap(MARKET_ID)).totalSupplyShares,
            mc.market(Id.wrap(MARKET_ID)).totalBorrowAssets,
            mc.market(Id.wrap(MARKET_ID)).totalBorrowShares,
            mc.market(Id.wrap(MARKET_ID)).lastUpdate
        );
    }

    function _cfg() internal view returns (CollateralActivationConfig memory) {
        return ctl.collateralActivationConfig();
    }

    function _logMkt(string memory tag) internal view {
        (uint256 sa, uint256 ss, uint256 ba, uint256 bs,) = _mkt();
        console2.log(tag);
        console2.log("  supplyAssets", sa);
        console2.log("  supplyShares", ss);
        console2.log("  borrowAssets", ba);
        console2.log("  borrowShares", bs);
    }
}
