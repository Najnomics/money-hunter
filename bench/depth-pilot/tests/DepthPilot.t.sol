// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {RevertContext, RevertOptions} from "@zetachain/protocol-contracts/contracts/zevm/interfaces/IGatewayZEVM.sol";
import {MessageContext as ZContext} from "@zetachain/protocol-contracts/contracts/zevm/interfaces/UniversalContract.sol";
import {MessageContext as EvmMessageContext} from "@zetachain/protocol-contracts/contracts/evm/interfaces/IGatewayEVM.sol";
import {GatewaySend} from "../contracts/GatewaySend.sol";
import {GatewayCrossChain} from "../contracts/GatewayCrossChain.sol";
import {GatewayTransferNative} from "../contracts/GatewayTransferNative.sol";
import {ERC20Mock} from "../contracts/mocks/ERC20Mock.sol";
import {ZRC20Mock} from "../contracts/mocks/ZRC20Mock.sol";
import {DODORouteProxyMock} from "../contracts/mocks/DODORouteProxyMock.sol";

contract DummyEVMGateway {
    uint256 public lastAmount;
    address public lastAsset;

    function depositAndCall(
        address,
        uint256 amount,
        address asset,
        bytes calldata,
        RevertOptions calldata
    ) external {
        IERC20(asset).transferFrom(msg.sender, address(this), amount);
        lastAmount = amount;
        lastAsset = asset;
    }

    function depositAndCall(address, bytes calldata, RevertOptions calldata) external payable {
        lastAmount = msg.value;
        lastAsset = 0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE;
    }
}

contract RecordWithdrawGateway {
    bytes public lastRevertMessage;

    function withdraw(
        bytes memory,
        uint256 amount,
        address zrc20,
        RevertOptions calldata revertOptions
    ) external {
        lastRevertMessage = revertOptions.revertMessage;
        IERC20(zrc20).transferFrom(msg.sender, address(this), amount);
    }
}

contract DummyZEVMGateway {
    function withdraw(bytes memory, uint256 amount, address zrc20, RevertOptions calldata) external {
        IERC20(zrc20).transferFrom(msg.sender, address(this), amount);
    }

    function withdrawAndCall(
        bytes memory,
        uint256 amount,
        address zrc20,
        bytes calldata,
        bytes calldata,
        RevertOptions calldata
    ) external {
        IERC20(zrc20).transferFrom(msg.sender, address(this), amount);
    }
}

contract DepthPilotTest is Test {
    address constant ETH = 0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE;
    address user1 = address(0x111);
    address user2 = address(0x222);
    address treasury = address(0x123);

    DummyEVMGateway evmGateway;
    DummyZEVMGateway zeGateway;
    GatewaySend send;
    GatewayCrossChain cross;
    GatewayTransferNative native;
    DODORouteProxyMock router;
    ERC20Mock tokenA;
    ERC20Mock tokenB;
    ZRC20Mock z1;
    ZRC20Mock z2;
    ZRC20Mock z3;
    ZRC20Mock btcZ;

    function setUp() public {
        evmGateway = new DummyEVMGateway();
        zeGateway = new DummyZEVMGateway();
        router = new DODORouteProxyMock();
        tokenA = new ERC20Mock("A", "A", 18);
        tokenB = new ERC20Mock("B", "B", 18);
        z1 = new ZRC20Mock("Z1", "Z1", 18);
        z2 = new ZRC20Mock("Z2", "Z2", 18);
        z3 = new ZRC20Mock("Z3", "Z3", 18);
        btcZ = new ZRC20Mock("BTCZ", "BTCZ", 18);
        btcZ.setGasZRC20(address(btcZ));
        btcZ.setGasFee(1e18);

        router.setPrice(address(tokenA), address(tokenB), 2e18);
        router.setPrice(address(tokenB), address(tokenA), 5e17);
        router.setPrice(address(tokenB), address(tokenB), 1e18);
        router.setPrice(address(z1), address(z2), 2e18);
        router.setPrice(address(z3), address(z2), 1e18);
        router.setPrice(address(z2), address(btcZ), 2e18);

        GatewaySend sendImpl = new GatewaySend();
        send = GatewaySend(
            payable(
                address(
                    new ERC1967Proxy(
                        address(sendImpl),
                        abi.encodeWithSignature(
                            "initialize(address,address,address,uint256)",
                            address(evmGateway),
                            address(router),
                            address(router),
                            100000
                        )
                    )
                )
            )
        );

        GatewayCrossChain crossImpl = new GatewayCrossChain();
        cross = GatewayCrossChain(
            payable(
                address(
                    new ERC1967Proxy(
                        address(crossImpl),
                        abi.encodeWithSignature(
                            "initialize(address,address,address,address,uint256,uint256,uint256)",
                            address(zeGateway),
                            treasury,
                            address(router),
                            address(router),
                            0,
                            10,
                            100000
                        )
                    )
                )
            )
        );

        GatewayTransferNative nativeImpl = new GatewayTransferNative();
        native = GatewayTransferNative(
            payable(
                address(
                    new ERC1967Proxy(
                        address(nativeImpl),
                        abi.encodeWithSignature(
                            "initialize(address,address,address,address,uint256,uint256,uint256)",
                            address(zeGateway),
                            treasury,
                            address(router),
                            address(router),
                            0,
                            10,
                            100000
                        )
                    )
                )
            )
        );

        vm.deal(user1, 100 ether);
        vm.deal(address(router), 1000 ether);
        tokenA.mint(user1, 1000 ether);
        tokenB.mint(address(router), 1000 ether);
        tokenA.mint(address(router), 1000 ether);
        z1.mint(address(router), 1000 ether);
        z2.mint(address(router), 1000 ether);
        z3.mint(address(router), 1000 ether);
        btcZ.mint(address(router), 1000 ether);
    }

    function _mix(address fromToken, address toToken, uint256 amt) internal view returns (bytes memory) {
        bytes memory encoded = abi.encodePacked(fromToken, toToken, amt, uint256(0), uint256(0), uint256(0), uint256(block.timestamp + 600));
        encoded = bytes.concat(
            encoded,
            abi.encodePacked(uint8(1), address(0)),
            abi.encodePacked(uint8(1), address(0)),
            abi.encodePacked(uint8(1), address(0)),
            abi.encodePacked(uint8(1), uint16(0)),
            abi.encodePacked(uint16(0))
        );
        return encoded;
    }

    function _nativeMsg(address target, bytes memory receiver, bytes memory swapData) internal pure returns (bytes memory) {
        return abi.encodePacked(bytes20(target), uint16(20), uint16(receiver.length), bytes20(address(0x111)), receiver, swapData);
    }

    function test_SendMixSwapDrainsLeftoverInventory() public {
        uint256 leftover = 50 ether;
        uint256 userPay = 10 ether;
        tokenB.mint(address(send), leftover);

        bytes memory swapData = _mix(address(tokenB), address(tokenA), leftover);
        vm.startPrank(user1);
        tokenA.approve(address(send), userPay);
        send.depositAndCall(address(tokenA), userPay, swapData, address(0x55), address(tokenA), 7000, abi.encodePacked(user2));
        vm.stopPrank();

        assertEq(tokenB.balanceOf(address(send)), 0);
    }

    function test_SendForwardsMsgValueOnErc20Swap() public {
        uint256 amount = 10 ether;
        uint256 stray = 1 ether;
        uint256 before = address(router).balance;
        bytes memory swapData = _mix(address(tokenA), address(tokenB), amount);
        vm.startPrank(user1);
        tokenA.approve(address(send), amount);
        send.depositAndCall{value: stray}(
            address(tokenA), amount, swapData, address(0x55), address(tokenB), 7000, abi.encodePacked(user2)
        );
        vm.stopPrank();
        assertEq(address(router).balance, before + stray);
    }

    function test_SendEthDepositUsesMsgValueNotAmount() public {
        uint256 amount = 1 ether;
        uint256 value = 3 ether;
        vm.prank(user1);
        send.depositAndCall{value: value}(address(0x55), amount, ETH, 7000, abi.encodePacked(user2));
        assertEq(evmGateway.lastAmount(), value);
    }

    function test_NativeOnCallMixSwapWrongFromTokenDrainsLeftover() public {
        uint256 leftover = 5 ether;
        uint256 credited = 20 ether;
        z3.mint(address(native), leftover);
        z1.mint(address(native), credited);
        bytes memory swapData = _mix(address(z3), address(z2), leftover);
        bytes memory message = bytes.concat(bytes32(uint256(1)), _nativeMsg(address(z2), abi.encodePacked(user2), swapData));
        vm.prank(address(zeGateway));
        native.onCall(ZContext({origin: "", sender: address(this), chainID: 1}), address(z1), credited, message);
        assertEq(z3.balanceOf(address(native)), 0);
        assertGt(z2.balanceOf(user2), 0);
        assertEq(z1.balanceOf(address(native)), credited);
    }

    function test_NativeOnCallFeeNotSubtractedFromSwapAmount() public {
        native.setFeePercent(100);
        uint256 credited = 100 ether;
        z1.mint(address(native), credited);
        bytes memory swapData = _mix(address(z1), address(z2), credited);
        bytes memory message = bytes.concat(bytes32(uint256(2)), _nativeMsg(address(z2), abi.encodePacked(user2), swapData));

        vm.prank(address(zeGateway));
        vm.expectRevert();
        native.onCall(ZContext({origin: "", sender: address(this), chainID: 1}), address(z1), credited, message);

        z1.mint(address(native), 10 ether);
        uint256 inventory = z1.balanceOf(address(native));
        vm.prank(address(zeGateway));
        native.onCall(ZContext({origin: "", sender: address(this), chainID: 1}), address(z1), credited, message);
        assertEq(z1.balanceOf(address(native)), inventory - credited - 10 ether);
        assertEq(z1.balanceOf(treasury), 10 ether);
    }

    function test_NativeWithdrawIsPublicDrain() public {
        uint256 stash = 40 ether;
        z1.mint(address(native), stash);
        vm.prank(address(native));
        z1.approve(address(zeGateway), stash);
        vm.prank(user1);
        native.withdraw(bytes32(uint256(9)), abi.encodePacked(user1), address(z1), stash);
        assertEq(z1.balanceOf(address(native)), 0);
        assertEq(z1.balanceOf(address(zeGateway)), stash);
    }

    function test_ClaimRefundNonEvmWalletAnyoneCanTake() public {
        bytes32 id = bytes32(uint256(42));
        bytes memory btcWallet = hex"00112233445566778899aabbccddeeff0011223344";
        uint256 amount = 7 ether;
        z1.mint(address(cross), amount);
        vm.prank(address(zeGateway));
        cross.onRevert(
            RevertContext({
                sender: address(this),
                asset: address(z1),
                amount: amount,
                revertMessage: bytes.concat(id, btcWallet)
            })
        );
        vm.prank(user1);
        cross.claimRefund(id);
        assertEq(z1.balanceOf(user1), amount);

        bytes32 id2 = bytes32(uint256(43));
        z2.mint(address(native), amount);
        vm.prank(address(zeGateway));
        native.onRevert(
            RevertContext({
                sender: address(this),
                asset: address(z2),
                amount: amount,
                revertMessage: bytes.concat(id2, btcWallet)
            })
        );
        vm.prank(user2);
        native.claimRefund(id2);
        assertEq(z2.balanceOf(user2), amount);
    }

    function test_ClaimRefundEvmWalletEnforcesReceiver() public {
        bytes32 id = bytes32(uint256(44));
        uint256 amount = 3 ether;
        z1.mint(address(cross), amount);
        vm.prank(address(zeGateway));
        cross.onRevert(
            RevertContext({
                sender: address(this),
                asset: address(z1),
                amount: amount,
                revertMessage: bytes.concat(id, bytes20(user2))
            })
        );
        // length-52 revert pays immediately in onRevert; nothing is stored for claim.
        assertEq(z1.balanceOf(user2), amount);
        vm.prank(user1);
        vm.expectRevert(bytes("REFUND_NOT_EXIST"));
        cross.claimRefund(id);
    }

    function test_NativeEthSentinelFeeTransferReverts() public {
        native.setFeePercent(10);
        bytes memory message = abi.encodePacked(
            bytes4(uint32(1)),
            bytes20(address(z1)),
            uint16(20),
            uint16(20),
            uint16(0),
            uint16(0),
            uint16(0),
            uint16(0),
            bytes20(user1),
            bytes20(user2)
        );
        vm.prank(user1);
        vm.expectRevert();
        native.withdrawToNativeChain{value: 5 ether}(ETH, 5 ether, message);
    }

    function test_NativeWithdrawTruncatesRevertReceiverTo20Bytes() public {
        RecordWithdrawGateway recorder = new RecordWithdrawGateway();
        native.setGateway(payable(address(recorder)));
        uint256 amount = 1 ether;
        z1.mint(address(native), amount);
        vm.prank(address(native));
        z1.approve(address(recorder), amount);
        bytes memory btcReceiver = hex"9999888877776666555544443333222211110000aa";
        native.withdraw(bytes32(uint256(7)), btcReceiver, address(z1), amount);
        bytes memory rm = recorder.lastRevertMessage();
        assertEq(rm.length, 52);
        bytes memory suffix = new bytes(20);
        for (uint256 i = 0; i < 20; i++) {
            suffix[i] = rm[32 + i];
        }
        assertEq(address(bytes20(suffix)), address(bytes20(btcReceiver)));
        assertEq(btcReceiver.length, 21);
    }

    function test_CrossChainMixSwapWrongFromTokenDrainsLeftover() public {
        uint256 leftover = 4 ether;
        uint256 credited = 8 ether;
        z2.mint(address(cross), leftover);
        z1.mint(address(cross), credited);
        bytes memory swapDataZ = _mix(address(z2), address(btcZ), leftover);
        bytes memory inner = abi.encodePacked(
            bytes4(uint32(8332)),
            bytes20(address(btcZ)),
            uint16(20),
            uint16(21),
            uint16(swapDataZ.length),
            uint16(0),
            uint16(0),
            uint16(0),
            bytes20(user1),
            hex"00112233445566778899aabbccddeeff0011223344",
            swapDataZ
        );
        bytes memory message = bytes.concat(bytes32(uint256(8)), inner);
        vm.prank(address(zeGateway));
        cross.onCall(ZContext({origin: "", sender: address(this), chainID: 1}), address(z1), credited, message);
        assertEq(z2.balanceOf(address(cross)), 0);
    }

    function test_SendOnCallMixSwapWrongFromTokenDrainsLeftover() public {
        uint256 leftover = 6 ether;
        uint256 amount = 2 ether;
        tokenB.mint(address(send), leftover);
        tokenA.mint(address(evmGateway), amount);
        bytes memory swapData = _mix(address(tokenB), address(tokenB), leftover);
        bytes memory message = abi.encodePacked(
            bytes32(uint256(11)),
            bytes32(amount),
            uint16(20),
            uint16(40 + swapData.length),
            bytes20(user2),
            bytes20(address(tokenA)),
            bytes20(address(tokenB)),
            swapData
        );
        vm.startPrank(address(evmGateway));
        tokenA.approve(address(send), amount);
        send.onCall(EvmMessageContext({sender: address(this)}), message);
        vm.stopPrank();
        assertEq(tokenB.balanceOf(address(send)), 0);
        assertEq(tokenB.balanceOf(user2), leftover);
    }
}
