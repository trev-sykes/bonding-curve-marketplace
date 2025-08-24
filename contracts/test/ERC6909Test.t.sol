// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import "forge-std/Test.sol";
import "../src/ERC6909.sol";

contract ERC6909Test is Test {
    ERC6909 token;
    address alice = address(0x1);
    address bob = address(0x2);
    address carol = address(0x3);
    address dex = address(0x4);

    uint256 tokenId;

    function setUp() public {
        token = new ERC6909();
        tokenId = token.create("TestToken", "TT", "ipfs://token-uri", alice, 1000);
    }

    function testInitialMint() public view {
        assertEq(token.balanceOf(alice, tokenId), 1000);
        assertEq(token.totalSupply(tokenId), 1000);
    }

    function testTransfer() public {
        vm.prank(alice);
        token.transfer(bob, tokenId, 200);

        assertEq(token.balanceOf(alice, tokenId), 800);
        assertEq(token.balanceOf(bob, tokenId), 200);
    }

    function testFailTransferInsufficientBalance() public {
        vm.prank(alice);
        token.transfer(bob, tokenId, 2000); // alice only has 1000, should revert
    }

    function testApproveAndTransferFrom() public {
        vm.prank(alice);
        token.approve(bob, tokenId, 300);

        // Bob transfers 100 from Alice to Carol
        vm.prank(bob);
        token.transferFrom(alice, carol, tokenId, 100);

        assertEq(token.balanceOf(alice, tokenId), 900);
        assertEq(token.balanceOf(carol, tokenId), 100);
        assertEq(token.allowance(alice, bob, tokenId), 200);
    }

    function testFailTransferFromWithoutApproval() public {
        vm.prank(bob);
        token.transferFrom(alice, carol, tokenId, 50); // no approval, should revert
    }

    function testSetOperatorAndTransferFrom() public {
        vm.prank(alice);
        token.setOperator(bob, true);

        // Bob transfers 150 tokens on behalf of Alice without allowance
        vm.prank(bob);
        token.transferFrom(alice, carol, tokenId, 150);

        assertEq(token.balanceOf(alice, tokenId), 850);
        assertEq(token.balanceOf(carol, tokenId), 150);
    }

    function testDexIsOperator() public {
        // Addresses from your setup
        address owner = alice; // 0x1
        address spender = dex; // 0x4 (the dex/operator)
        address recipient = carol; // 0x3
        uint256 amountToTransfer = 400;

        // Owner approves spender (dex) for amountToTransfer tokens
        vm.prank(owner);
        token.approve(spender, tokenId, amountToTransfer);

        // Spender (dex) transfers tokens from owner to recipient
        vm.prank(spender);
        token.transferFrom(owner, recipient, tokenId, amountToTransfer);

        // Assert balances updated correctly
        assertEq(token.balanceOf(owner, tokenId), 1000 - amountToTransfer);
        assertEq(token.balanceOf(recipient, tokenId), amountToTransfer);

        // Assert allowance decreased accordingly
        assertEq(token.allowance(owner, spender, tokenId), 0);
    }

    function testBurn() public {
        vm.prank(alice);
        token.burn(tokenId, 200);

        assertEq(token.balanceOf(alice, tokenId), 800);
        assertEq(token.totalSupply(tokenId), 800);
    }

    function testFailBurnMoreThanBalance() public {
        vm.prank(alice);
        token.burn(tokenId, 2000); // alice only has 1000, should revert
    }

    function testSelfTransferByOperator() public {
        vm.prank(alice);
        token.setOperator(bob, true);

        // Use selfTransfer as operator to move tokens from Alice to Bob
        vm.prank(bob);
        bool success = token.selfTransfer(alice, bob, tokenId, 300);
        assertTrue(success);

        assertEq(token.balanceOf(alice, tokenId), 700);
        assertEq(token.balanceOf(bob, tokenId), 300);
    }

    function testFailSelfTransferByUnauthorized() public {
        vm.prank(carol);
        token.selfTransfer(alice, carol, tokenId, 100); // Carol not operator or dex, should revert
    }

    function testFailTransferToZeroAddress() public {
        vm.prank(alice);
        token.transfer(address(0), tokenId, 100); // should revert
    }

    function testFailTransferFromZeroAddress() public {
        vm.prank(alice);
        token.transferFrom(address(0), bob, tokenId, 100); // should revert because from zero address
    }
}
