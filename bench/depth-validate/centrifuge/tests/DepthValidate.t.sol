// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity 0.8.21;

import "./TestSetup.t.sol";

/// Distinguishing regressions for depth-validate candidates. Pin 0048f73.
contract DepthValidateTest is TestSetup {
    uint64 constant POOL = 1;
    bytes16 constant TRANCHE = bytes16(uint128(1));
    uint128 constant CURRENCY_ID = 1;
    uint256 constant AMOUNT = 1_000_000;
    uint128 constant PRICE = 1e18;
    address constant ATTACKER = address(0xA11CE);

    function _pool() internal returns (LiquidityPool lPool) {
        address addr = deployLiquidityPool(POOL, erc20.decimals(), "Tranche", "TRN", TRANCHE, CURRENCY_ID);
        lPool = LiquidityPool(addr);
        homePools.updateTrancheTokenPrice(POOL, TRANCHE, CURRENCY_ID, PRICE);
    }

    function _until() internal view returns (uint64) {
        return uint64(block.timestamp + 365 days);
    }

    function _member(address who) internal {
        homePools.updateMember(POOL, TRANCHE, who, _until());
    }

    function _fundInvest(LiquidityPool lPool, address investor, uint256 amount) internal {
        erc20.mint(investor, amount);
        vm.prank(investor);
        erc20.approve(address(investmentManager), type(uint256).max);
        _member(investor);
        vm.prank(investor);
        lPool.requestDeposit(amount, investor);
        uint128 currencyId = poolManager.currencyAddressToId(address(erc20));
        homePools.isExecutedCollectInvest(
            POOL, TRANCHE, bytes32(bytes20(investor)), currencyId, uint128(amount), uint128(amount)
        );
    }

    function _permitDigest(ERC20 token, address owner, address spender, uint256 value, uint256 nonce, uint256 deadline)
        internal
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked(
                "\x19\x01",
                token.DOMAIN_SEPARATOR(),
                keccak256(abi.encode(token.PERMIT_TYPEHASH(), owner, spender, value, nonce, deadline))
            )
        );
    }

    function test_StrangerDepositCollectsInvestorSharesToInvestor() public {
        LiquidityPool lPool = _pool();
        address investor = address(0xBEEF);
        _fundInvest(lPool, investor, AMOUNT);

        uint256 beforeShares = lPool.balanceOf(investor);
        vm.prank(ATTACKER);
        uint256 shares = lPool.deposit(AMOUNT, investor);

        assertGt(shares, 0);
        assertEq(lPool.balanceOf(investor), beforeShares + shares);
        assertEq(lPool.balanceOf(ATTACKER), 0);
        assertEq(lPool.maxDeposit(investor), 0);
    }

    function test_StrangerMintCollectsInvestorSharesToInvestor() public {
        LiquidityPool lPool = _pool();
        address investor = address(0xBEEF);
        _fundInvest(lPool, investor, AMOUNT);

        uint256 maxShares = lPool.maxMint(investor);
        assertGt(maxShares, 0);

        vm.prank(ATTACKER);
        uint256 assets = lPool.mint(maxShares, investor);

        assertGt(assets, 0);
        assertEq(lPool.balanceOf(investor), maxShares);
        assertEq(lPool.balanceOf(ATTACKER), 0);
        assertEq(lPool.maxMint(investor), 0);
    }

    function test_DepositSucceedsWhileRootPaused() public {
        LiquidityPool lPool = _pool();
        address investor = address(0xBEEF);
        _fundInvest(lPool, investor, AMOUNT);

        root.pause();
        assertTrue(root.paused());

        vm.prank(ATTACKER);
        vm.expectRevert(bytes("Gateway/paused"));
        lPool.collectDeposit(investor);

        vm.prank(ATTACKER);
        uint256 shares = lPool.deposit(AMOUNT, investor);
        assertGt(shares, 0);
        assertEq(lPool.balanceOf(investor), shares);
    }

    function test_ConvertToSharesIgnoresLastPriceUpdateAge() public {
        LiquidityPool lPool = _pool();
        uint256 sharesFresh = lPool.convertToShares(AMOUNT);
        uint256 updatedAt = lPool.lastPriceUpdate();
        assertGt(updatedAt, 0);

        vm.warp(block.timestamp + 365 days);
        uint256 sharesStale = lPool.convertToShares(AMOUNT);
        assertEq(sharesFresh, sharesStale);
        assertEq(lPool.lastPriceUpdate(), updatedAt);
        assertGt(block.timestamp - lPool.lastPriceUpdate(), 364 days);
    }

    function test_RequestDepositWithPermitAnyoneCanLockOwner() public {
        LiquidityPool lPool = _pool();
        uint256 pk = 0xA11CE;
        address owner = vm.addr(pk);
        _member(owner);
        erc20.mint(owner, AMOUNT);

        uint256 deadline = block.timestamp + 1 days;
        bytes32 digest = _permitDigest(erc20, owner, address(investmentManager), AMOUNT, erc20.nonces(owner), deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);

        vm.prank(ATTACKER);
        lPool.requestDepositWithPermit(AMOUNT, owner, deadline, v, r, s);

        assertEq(erc20.balanceOf(owner), 0);
        assertEq(erc20.balanceOf(address(escrow)), AMOUNT);
    }

    function test_RequestRedeemWithPermitAnyoneCanLockOwnerShares() public {
        LiquidityPool lPool = _pool();
        uint256 pk = 0xB0B;
        address owner = vm.addr(pk);
        _fundInvest(lPool, owner, AMOUNT);
        vm.prank(owner);
        lPool.deposit(AMOUNT, owner);
        uint256 shares = lPool.balanceOf(owner);
        assertGt(shares, 0);

        TrancheToken share = TrancheToken(address(lPool.share()));
        uint256 deadline = block.timestamp + 1 days;
        bytes32 digest =
            _permitDigest(share, owner, address(investmentManager), shares, share.nonces(owner), deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);

        vm.prank(ATTACKER);
        lPool.requestRedeemWithPermit(shares, owner, deadline, v, r, s);

        assertEq(lPool.balanceOf(owner), 0);
        assertEq(share.balanceOf(address(escrow)), shares);
    }

    function test_HandleTransferDrainsLeftoverEscrow() public {
        LiquidityPool lPool = _pool();
        lPool; // pool deploy registers currency
        erc20.mint(address(escrow), AMOUNT);
        assertEq(erc20.balanceOf(address(escrow)), AMOUNT);

        homePools.incomingTransfer(CURRENCY_ID, bytes32(0), bytes32(bytes20(ATTACKER)), uint128(AMOUNT));
        assertEq(erc20.balanceOf(ATTACKER), AMOUNT);
        assertEq(erc20.balanceOf(address(escrow)), 0);
    }

    function test_AnyoneCanCollectDepositForInvestor() public {
        LiquidityPool lPool = _pool();
        address investor = address(0xBEEF);
        erc20.mint(investor, AMOUNT);
        vm.prank(investor);
        erc20.approve(address(investmentManager), type(uint256).max);
        _member(investor);
        vm.prank(investor);
        lPool.requestDeposit(AMOUNT, investor);

        vm.prank(ATTACKER);
        lPool.collectDeposit(investor);
    }
}
