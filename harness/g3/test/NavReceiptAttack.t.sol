// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Distinguishing G3: reclaimable receipt still sits in NAV/sharePrice.
contract NavReceiptAttack {
    uint256 public sharePrice = 1e18;
    uint256 public rebateReserve;
    uint256 public nav = 1e18;
    uint256 public outsiderShares;

    function settle(uint256) public {
        nav = nav + rebateReserve;
        sharePrice = nav;
    }

    function reclaim() public {
        nav -= rebateReserve;
        rebateReserve = 0;
        sharePrice = nav;
    }

    function test_attack_settle_sharePrice() public {
        rebateReserve = 5e17;
        settle(0);
        uint256 inflated = sharePrice;
        outsiderShares = 1e18 * 1e18 / inflated;
        reclaim();
        require(outsiderShares < 1e18, "outsider minted through reclaimable mark");
        require(sharePrice < inflated, "NAV still holds reclaimable receipt");
    }

    function test_attack_withdraw_rebate() public {
        rebateReserve = 2e17;
        settle(0);
        require(sharePrice > 1e18, "rebate not in sharePrice");
    }
}
