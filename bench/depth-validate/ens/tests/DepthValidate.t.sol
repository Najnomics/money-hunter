// SPDX-License-Identifier: MIT
pragma solidity ^0.8.2;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import "../src/ERC20MultiDelegate.sol";

contract HolderUser is ERC1155Holder {
    function run(
        ERC20MultiDelegate multi,
        uint256[] calldata sources,
        uint256[] calldata targets,
        uint256[] calldata amounts
    ) external {
        multi.delegateMulti(sources, targets, amounts);
    }
}

contract VoteToken is ERC20Votes {
    constructor() ERC20("Vote", "VOTE") ERC20Permit("Vote") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract DepthValidateTest is Test, ERC1155Holder {
    VoteToken token;
    ERC20MultiDelegate multi;
    address delegateA = address(0xA11CE);
    address delegateB = address(0xB0B);

    function setUp() public {
        token = new VoteToken();
        multi = new ERC20MultiDelegate(token, "https://ens.invalid/{id}");
        token.mint(address(this), 1_000 ether);
        token.approve(address(multi), type(uint256).max);
    }

    function test_SetUriOnlyOwner() public {
        vm.prank(address(0xBAD));
        vm.expectRevert("Ownable: caller is not the owner");
        multi.setUri("x");
        multi.setUri("https://ok/{id}");
    }

    function test_DepositAndWithdrawRoundTrip() public {
        uint256[] memory sources = new uint256[](0);
        uint256[] memory targets = new uint256[](1);
        uint256[] memory amounts = new uint256[](1);
        targets[0] = uint256(uint160(delegateA));
        amounts[0] = 100 ether;
        multi.delegateMulti(sources, targets, amounts);
        assertEq(multi.balanceOf(address(this), targets[0]), 100 ether);

        uint256[] memory src = new uint256[](1);
        src[0] = targets[0];
        uint256[] memory tgt = new uint256[](0);
        multi.delegateMulti(src, tgt, amounts);
        assertEq(token.balanceOf(address(this)), 1_000 ether);
        assertEq(multi.balanceOf(address(this), targets[0]), 0);
    }

    function test_PackedIdHighBitsShareProxy() public {
        uint256 lowId = uint256(uint160(delegateA));
        uint256 highId = lowId + (uint256(1) << 160);

        uint256[] memory sources = new uint256[](0);
        uint256[] memory targets = new uint256[](1);
        uint256[] memory amounts = new uint256[](1);
        targets[0] = highId;
        amounts[0] = 40 ether;
        multi.delegateMulti(sources, targets, amounts);
        assertEq(multi.balanceOf(address(this), highId), 40 ether);
        assertEq(multi.balanceOf(address(this), lowId), 0);

        // Second user deposits against the truncated address (same CREATE2 proxy).
        HolderUser user2 = new HolderUser();
        token.mint(address(user2), 40 ether);
        vm.startPrank(address(user2));
        token.approve(address(multi), type(uint256).max);
        targets[0] = lowId;
        multi.delegateMulti(sources, targets, amounts);
        vm.stopPrank();
        assertEq(multi.balanceOf(address(user2), lowId), 40 ether);

        // Both 1155 ids claim the same proxy; combined 1155 (80) can exceed
        // neither user's check if one reimburses using the proxy's full bag
        // via _reimburse + matching 1155 burn of *their* id only.
        // High-id holder withdraws 40: proxy had 80, left 40 for user2.
        uint256[] memory src = new uint256[](1);
        src[0] = highId;
        uint256[] memory tgt = new uint256[](0);
        multi.delegateMulti(src, tgt, amounts);
        assertEq(token.balanceOf(address(this)), 1_000 ether);
        assertEq(multi.balanceOf(address(user2), lowId), 40 ether);
    }

    /// High-bit 1155 is minted, but `_processDelegation` reads
    /// `balanceOf(uint160(source))` — the truncated id — so a holder of only
    /// the packed id cannot move the proxy's tokens to another delegate.
    function test_HighBitIdCannotProcessDelegation() public {
        uint256 highId = uint256(uint160(delegateA)) + (uint256(1) << 160);
        uint256[] memory sources = new uint256[](0);
        uint256[] memory targets = new uint256[](1);
        uint256[] memory amounts = new uint256[](1);
        targets[0] = highId;
        amounts[0] = 10 ether;
        multi.delegateMulti(sources, targets, amounts);

        uint256[] memory src = new uint256[](1);
        uint256[] memory tgt = new uint256[](1);
        src[0] = highId;
        tgt[0] = uint256(uint160(delegateB));
        vm.expectRevert();
        multi.delegateMulti(src, tgt, amounts);
    }

    function test_AmountLengthMustMatchMaxSide() public {
        uint256[] memory sources = new uint256[](1);
        uint256[] memory targets = new uint256[](1);
        uint256[] memory amounts = new uint256[](2);
        sources[0] = uint256(uint160(delegateA));
        targets[0] = uint256(uint160(delegateB));
        amounts[0] = 1;
        amounts[1] = 1;
        vm.expectRevert("Delegate: The number of amounts must be equal to the greater of the number of sources or targets");
        multi.delegateMulti(sources, targets, amounts);
    }
}
