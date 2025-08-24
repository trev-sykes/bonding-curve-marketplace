// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import "forge-std/Test.sol";
import "../src/ERC6909.sol";
import {ETHBackedTokenMinter} from "../src/EthBackedTokenMinter.sol";

contract ETHBackedTokenMinterTest is Test {
    ERC6909 public token;
    ETHBackedTokenMinter public minter;

    address user = address(0xABCD);
    uint256 constant BASE_PRICE = 1e12; // 0.000001 ETH
    uint256 constant SLOPE = 5e11; // 0.0000005 ETH

    function setUp() public {
        vm.deal(user, 10 ether);
        token = new ERC6909();
        minter = new ETHBackedTokenMinter(address(token), user);
    }

    function testCreateAndMintToken() public {
        uint256 tokenId = minter.createToken("MyToken", "MTK", "uri");

        assertEq(token.symbol(tokenId), "MTK");
        assertEq(token.totalSupply(tokenId), 0);

        vm.startPrank(user);
        minter.mint{value: 0.00001 ether}(tokenId);
        vm.stopPrank();

        uint256 balance = token.balanceOf(user, tokenId);
        assertGt(balance, 0);

        uint256 reserve = minter.getReserve(tokenId);
        assertGt(reserve, 0);
    }

    function testMintRespectsLimit() public {
        uint256 tokenId = minter.createToken("LimitToken", "LMT", "uri");

        vm.deal(user, 10 ether);
        vm.startPrank(user);

        // Expect revert due to max 1000 token mint limit
        vm.expectRevert("Mint amount exceeds limit");
        minter.mint{value: 10 ether}(tokenId);

        vm.stopPrank();
    }

    function testBurnAndRefund() public {
        uint256 tokenId = minter.createToken("Burnable", "BRN", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.00005 ether}(tokenId);
        token.setOperator(address(minter), true);
        uint256 tokens = token.balanceOf(user, tokenId);
        uint256 balanceBefore = user.balance;

        minter.burn(tokenId, tokens);
        vm.stopPrank();

        assertEq(token.balanceOf(user, tokenId), 0);
        assertGt(user.balance, balanceBefore);
    }

    function testPriceIncreasesWithSupply() public {
        uint256 tokenId = minter.createToken("Curve", "CRV", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.00001 ether}(tokenId);
        uint256 priceAfter1 = minter.getPrice(tokenId);
        minter.mint{value: 0.00002 ether}(tokenId);
        uint256 priceAfter2 = minter.getPrice(tokenId);
        vm.stopPrank();

        assertGt(priceAfter2, priceAfter1);
    }

    function testMintRefundsExcessETH() public {
        uint256 tokenId = minter.createToken("Refund", "RFD", "uri");
        uint256 userStart = user.balance;

        vm.startPrank(user);
        minter.mint{value: 0.001 ether}(tokenId);
        vm.stopPrank();

        uint256 userEnd = user.balance;
        assertLt(userEnd, userStart);
        assertGt(userEnd, userStart - 0.001 ether);
    }

    function testBurnZeroTokens() public {
        uint256 tokenId = minter.createToken("BurnZero", "BZ", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.00001 ether}(tokenId);
        vm.expectRevert("Nothing to burn");
        minter.burn(tokenId, 0);
        vm.stopPrank();
    }

    function testBurnMoreThanSupply() public {
        uint256 tokenId = minter.createToken("BurnMore", "BM", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.00001 ether}(tokenId);
        uint256 balance = token.balanceOf(user, tokenId);
        vm.expectRevert("Not enough supply");
        minter.burn(tokenId, balance + 1);
        vm.stopPrank();
    }

    function testBurnFailsWithoutReserve() public {
        uint256 tokenId = minter.createToken("Fail", "FAL", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.00001 ether}(tokenId);
        token.setOperator(address(minter), true);
        vm.stopPrank();

        vm.prank(address(minter));
        payable(address(0xdead)).transfer(0.00001 ether);

        vm.startPrank(user);
        vm.expectRevert("Failed to send refund");
        minter.burn(tokenId, 1);
        vm.stopPrank();
    }

    function testDustFailsToMint() public {
        uint256 tokenId = minter.createToken("Dust", "DST", "uri");

        vm.startPrank(user);
        vm.expectRevert("Not enough ETH to mint any tokens");
        minter.mint{value: 500}(tokenId); // 500 wei, less than BASE_PRICE
        vm.stopPrank();
    }

    function testNoOverflowLargeMint() public {
        uint256 tokenId = minter.createToken("Big", "BIG", "uri");

        vm.deal(user, 1e22); // 10,000 ETH
        vm.startPrank(user);

        // Expect revert due to exceeding the 1000-token cap
        vm.expectRevert("Mint amount exceeds limit");
        minter.mint{value: 1e22}(tokenId);
    }

    function testRefundAmountIsAccurate() public {
        uint256 tokenId = minter.createToken("RefundExact", "RFX", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.0001 ether}(tokenId);
        token.setOperator(address(minter), true);
        uint256 tokens = token.balanceOf(user, tokenId);
        uint256 supply = token.totalSupply(tokenId);

        uint256 expectedRefund = tokens * BASE_PRICE + SLOPE * (tokens * (supply - 1) - (tokens * (tokens - 1)) / 2);
        uint256 balanceBefore = user.balance;
        minter.burn(tokenId, tokens);
        uint256 balanceAfter = user.balance;
        vm.stopPrank();

        assertApproxEqAbs(balanceAfter, balanceBefore + expectedRefund, 1e10); // 0.00000001 ETH tolerance
    }

    function testBurnRefundFail() public {
        uint256 tokenId = minter.createToken("RefundFail", "RF", "uri");

        vm.startPrank(user);
        minter.mint{value: 0.00005 ether}(tokenId);
        token.setOperator(address(minter), true);
        uint256 tokens = token.balanceOf(user, tokenId);
        vm.stopPrank(); // <-- stop user prank before the next prank

        // Drain contract ETH to cause refund failure
        vm.prank(address(minter));
        payable(address(0xdead)).transfer(address(minter).balance);

        vm.startPrank(user); // restart prank for user for burn
        vm.expectRevert("Failed to send refund");
        minter.burn(tokenId, tokens);
        vm.stopPrank();
    }

    function testFuzz_GetValueOfInvalidInputs(uint256 fuzzTokenId, uint256 fuzzAmount) public {
        fuzzTokenId = fuzzTokenId == 0 ? 999999 : fuzzTokenId;

        vm.expectRevert("Invalid token");
        minter.getValueOf(fuzzTokenId, 1);

        uint256 tokenId = minter.createToken("ValidToken", "VTK", "uri");

        vm.prank(user);
        minter.mint{value: 0.0001 ether}(tokenId);

        uint256 supply = token.totalSupply(tokenId);
        fuzzAmount = supply + 1;

        vm.expectRevert("Not enough supply");
        minter.getValueOf(tokenId, fuzzAmount);
    }

    function testMintExactPrice() public {
        uint256 tokenId = minter.createToken("ExactPrice", "EXA", "uri");
        uint256 price = minter.getPrice(tokenId);

        vm.deal(user, price);
        vm.startPrank(user);
        minter.mint{value: price}(tokenId);
        vm.stopPrank();

        uint256 balance = token.balanceOf(user, tokenId);
        assertEq(balance, 1);
    }

    function testReserveSupplyInvariant() public {
        uint256 tokenId = minter.createToken("Invariant", "INV", "uri");
        vm.deal(user, 1 ether);
        vm.startPrank(user);

        // Mint tokens multiple times
        minter.mint{value: 0.0001 ether}(tokenId);
        minter.mint{value: 0.0002 ether}(tokenId);
        minter.mint{value: 0.0003 ether}(tokenId);

        uint256 reserveBefore = minter.getReserve(tokenId);
        uint256 supplyBefore = token.totalSupply(tokenId);

        uint256 balance = token.balanceOf(user, tokenId);
        token.setOperator(address(minter), true);

        // Burn half tokens
        uint256 burnAmount = balance / 2;
        minter.burn(tokenId, burnAmount);

        uint256 reserveAfter = minter.getReserve(tokenId);
        uint256 supplyAfter = token.totalSupply(tokenId);

        // Reserve should decrease and supply decrease accordingly
        assertLt(reserveAfter, reserveBefore);
        assertLt(supplyAfter, supplyBefore);

        vm.stopPrank();
    }

    function testFuzz_MintNeverExceedsCap(uint256 fuzzEth) public {
        uint256 tokenId = minter.createToken("Fuzz", "FZZ", "uri");

        fuzzEth = bound(fuzzEth, 0.001 ether, 1000 ether); // Output: uint256

        vm.deal(user, fuzzEth);
        vm.prank(user);

        try minter.mint{value: fuzzEth}(tokenId) {
            uint256 bal = token.balanceOf(user, tokenId);
            assertLe(bal, 1000);
        } catch {
            // Acceptable revert: could be dust or cap
        }
    }

    function testFuzz_MintInvalidToken(uint256 fuzzTokenId, uint256 fuzzEth) public {
        // Pick an invalid tokenId outside created range
        fuzzTokenId = fuzzTokenId == 0 ? 999999 : fuzzTokenId;

        // fuzzEth bounded to >0 for mint
        fuzzEth = bound(fuzzEth, 1, 10 ether);

        vm.deal(user, fuzzEth);
        vm.startPrank(user);

        vm.expectRevert("Invalid token");
        minter.mint{value: fuzzEth}(fuzzTokenId);

        vm.stopPrank();
    }

    function testFuzz_MintDustETH(uint256 fuzzEth) public {
        uint256 tokenId = minter.createToken("FuzzDust", "FDST", "uri");
        fuzzEth = bound(fuzzEth, 1, BASE_PRICE - 1);

        vm.deal(user, fuzzEth);
        vm.startPrank(user);

        vm.expectRevert("Not enough ETH to mint any tokens");
        minter.mint{value: fuzzEth}(tokenId);

        vm.stopPrank();
    }

    function testFuzz_MintExceedLimit(uint256 fuzzEth) public {
        uint256 tokenId = minter.createToken("FuzzLimit", "FLIM", "uri");
        fuzzEth = bound(fuzzEth, 1e18, 1e22); // Big ETH to exceed mint limit

        vm.deal(user, fuzzEth);
        vm.startPrank(user);

        vm.expectRevert("Mint amount exceeds limit");
        minter.mint{value: fuzzEth}(tokenId);

        vm.stopPrank();
    }
}
