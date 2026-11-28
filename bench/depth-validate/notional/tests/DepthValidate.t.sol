// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.29;

import "forge-std/src/Test.sol";
import "../src/proxy/AddressRegistry.sol";
import "../src/proxy/TimelockUpgradeableProxy.sol";
import "../src/proxy/Initializable.sol";
import "../src/AbstractYieldStrategy.sol";
import "../src/utils/Constants.sol";
import "../src/interfaces/Errors.sol";
import "../src/withdraws/GenericERC20.sol";
import "../src/interfaces/IWithdrawRequestManager.sol";
import "./Mocks.sol";

contract FakeLendingRouter {
    IYieldStrategy public vault;

    function setVault(IYieldStrategy v) external {
        vault = v;
    }

    function mintFor(address onBehalf, uint256 assets) external {
        if (vault.balanceOf(onBehalf) > 0) revert CannotEnterPosition();
        ERC20(vault.asset()).transferFrom(msg.sender, address(this), assets);
        ERC20(vault.asset()).approve(address(vault), assets);
        vault.mintShares(assets, onBehalf, "");
    }

    function giveNative(address user, uint256 shares) external {
        vault.allowTransfer(user, shares, user);
        ERC20(address(vault)).transfer(user, shares);
    }

    function liquidatePartial(address liquidator, address victim, uint256 take, uint256 give) external {
        uint256 held = ERC20(address(vault)).balanceOf(address(this));
        vault.preLiquidation(liquidator, victim, take, held);
        vault.postLiquidation(liquidator, victim, give);
    }
}

contract DepthValidateTest is Test {
    AddressRegistry public registry = ADDRESS_REGISTRY;
    MockERC20 public asset;
    MockWrapperERC20 public yieldTok;
    IYieldStrategy public y;
    FakeLendingRouter public router;
    address public admin = address(this);

    function deployAddressRegistry() public {
        address deployer = makeAddr("deployer");
        vm.prank(deployer);
        address impl = address(new AddressRegistry());
        TimelockUpgradeableProxy p = new TimelockUpgradeableProxy(
            impl, abi.encodeWithSelector(Initializable.initialize.selector, abi.encode(admin, admin, admin))
        );
        registry = AddressRegistry(address(p));
        assertEq(address(registry), address(ADDRESS_REGISTRY), "AddressRegistry is incorrect");
    }

    function setUp() public {
        deployAddressRegistry();
        asset = new MockERC20("Asset", "AST");
        yieldTok = new MockWrapperERC20(asset);
        MockYieldStrategy impl = new MockYieldStrategy(address(asset), address(yieldTok), 0);
        TimelockUpgradeableProxy yp = new TimelockUpgradeableProxy(
            address(impl), abi.encodeWithSelector(Initializable.initialize.selector, abi.encode("Vault", "VLT"))
        );
        y = IYieldStrategy(address(yp));

        router = new FakeLendingRouter();
        router.setVault(y);

        registry.setLendingRouter(address(router));
        registry.setWhitelistedVault(address(y), true);

        asset.approve(address(router), type(uint256).max);
        asset.approve(address(yieldTok), type(uint256).max);
    }

    function test_NativeShareTransferUnauthorized() public {
        router.mintFor(address(this), 1_000e18);
        router.giveNative(address(this), 100e18);
        address other = makeAddr("other");
        vm.expectRevert(
            abi.encodeWithSelector(UnauthorizedLendingMarketTransfer.selector, address(this), other, uint256(1e18))
        );
        ERC20(address(y)).transfer(other, 1e18);
    }

    function test_EnterBlockedWhenNativeBalance() public {
        router.mintFor(address(this), 1_000e18);
        uint256 shares = ERC20(address(y)).balanceOf(address(router));
        router.giveNative(address(this), shares);
        assertGt(y.balanceOf(address(this)), 0);
        vm.expectRevert(abi.encodeWithSelector(CannotEnterPosition.selector));
        router.mintFor(address(this), 1e18);
    }

    function test_LiquidateLeavesSharesOnRouter() public {
        address victim = makeAddr("victim");
        address liquidator = makeAddr("liq");
        router.mintFor(victim, 1_000e18);
        uint256 held = ERC20(address(y)).balanceOf(address(router));
        uint256 give = held / 2;
        router.liquidatePartial(liquidator, victim, held, give);
        assertEq(ERC20(address(y)).balanceOf(liquidator), give);
        assertEq(ERC20(address(y)).balanceOf(address(router)), held - give, "leftover shares on router");
    }

    function test_ProxyPauseBlocksFallback() public {
        TimelockUpgradeableProxy proxy = TimelockUpgradeableProxy(payable(address(y)));
        proxy.pause();
        vm.expectRevert(abi.encodeWithSelector(Paused.selector));
        y.collectFees();
        bytes4[] memory sel = new bytes4[](1);
        sel[0] = y.collectFees.selector;
        proxy.whitelistSelectors(sel, true);
        y.collectFees();
    }

    function test_ExecuteUpgradeBeforeDelayReverts() public {
        TimelockUpgradeableProxy proxy = TimelockUpgradeableProxy(payable(address(y)));
        MockYieldStrategy impl2 = new MockYieldStrategy(address(asset), address(yieldTok), 0);
        proxy.initiateUpgrade(address(impl2));
        vm.expectRevert(abi.encodeWithSelector(InvalidUpgrade.selector));
        proxy.executeUpgrade("");
        vm.warp(block.timestamp + proxy.UPGRADE_DELAY() + 1);
        proxy.executeUpgrade("");
    }

    function test_TokenizeWithdrawRequestRoundsDown() public {
        GenericERC20WithdrawRequestManager impl = new GenericERC20WithdrawRequestManager(address(yieldTok));
        TimelockUpgradeableProxy p = new TimelockUpgradeableProxy(
            address(impl), abi.encodeWithSelector(Initializable.initialize.selector, bytes(""))
        );
        GenericERC20WithdrawRequestManager wrm = GenericERC20WithdrawRequestManager(address(p));
        wrm.setApprovedVault(address(this), true);

        yieldTok.deposit(1_000e18);
        yieldTok.approve(address(wrm), type(uint256).max);
        uint256 req = wrm.initiateWithdraw(address(this), 100, 3, "");
        assertEq(req, 1);

        address to = makeAddr("to");
        wrm.tokenizeWithdrawRequest(address(this), to, 1);
        (WithdrawRequest memory fromW,) = wrm.getWithdrawRequest(address(this), address(this));
        (WithdrawRequest memory toW,) = wrm.getWithdrawRequest(address(this), to);
        // 100 * 1 / 3 = 33 (round down); remainder 67 stays with from
        assertEq(toW.yieldTokenAmount, 33);
        assertEq(fromW.yieldTokenAmount, 67);
        assertEq(toW.sharesAmount, 1);
        assertEq(fromW.sharesAmount, 2);
    }

}
