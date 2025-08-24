// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import "./ERC6909.sol";

/// @title ETHBackedTokenMinter - Create and trade shareable tokens backed by ETH with individual bonding curves
/// @notice This contract lets users create unique tokens (ERC6909) backed by ETH. Each token has its own bonding curve, metadata, and reserve.
///         Buyers can mint shares of a token by sending ETH, and sellers can burn tokens to reclaim ETH.
/// @dev Uses a quadratic bonding curve for mint pricing and burn refunds. ETH-backed reserves and price discovery.
///      Each token functions as a self-contained economy with transparent creator and protocol fees.
/// @author @freshly_mulched
contract ETHBackedTokenMinter {
    /// @notice The ERC6909 token contract that this minter interacts with
    ERC6909 public immutable token;

    /// @dev Stores metadata and state for each token created
    struct TokenMetadata {
        string name;
        string symbol;
        string uri;
        uint256 tokenId;
        uint256 reserve;
        uint256 totalSupply;
        address creator;
    }

    /// @notice Recipient who recieves .5% of mint fees
    address public protocolFeeRecipient;

    /// @notice Total fee percentage (100 = 1% in basis points)
    uint256 public constant FEE_BPS = 100;
    uint256 public constant FEE_DENOMINATOR = 10000;

    /// @notice Starting price for token minting (0.000001 ETH)
    uint256 public constant BASE_PRICE = 1e12;

    /// @notice Price increase per token minted (0.0000005 ETH)
    uint256 public constant SLOPE = 5e11;

    /// @notice Max mintable tokens per transaction
    uint256 public constant MAX_MINT_PER_TRANSACTION = 1000;

    /// @dev List of all tokenIds created through this contract
    uint256[] public allTokenIds;

    /// @dev Reentrancy guard flag to prevent multiple simultaneous calls to sensitive functions
    bool locked;

    /// @dev Used to validate existence of a tokenId
    mapping(uint256 => bool) public tokenExists;

    /// @dev Holds metadata for each token
    mapping(uint256 => TokenMetadata) internal tokenMetadata;

    /// @notice Emitted when a new token is created
    event TokenCreated(uint256 indexed tokenId, string name, string symbol, address creator);

    /// @notice Emitted when tokens are minted
    event Minted(
        address indexed buyer,
        uint256 indexed tokenId,
        uint256 amount,
        uint256 cost,
        uint256 newReserve,
        uint256 newTotalSupply
    );

    /// @notice Emitted when tokens are burned for ETH
    event Burned(
        address indexed seller,
        uint256 indexed tokenId,
        uint256 amount,
        uint256 refund,
        uint256 newReserve,
        uint256 newTotalSupply
    );

    /// @notice Emitted when the fee recipient changes
    event ProtocolFeeRecipientChanged(address oldRecipient, address newRecipient);

    /// @notice Prevents reentrancy attacks by blocking recursive calls to the modified function
    /// @dev Sets a lock before function execution and releases it after, ensuring single entry at a time
    modifier nonReentrant() {
        require(!locked, "nonReentrant");
        locked = true;
        _;
        locked = false;
    }

    /// @param _token Address of the ERC6909 token contract
    /// @param _feeRecipient Address of the receiver
    constructor(address _token, address _feeRecipient) {
        token = ERC6909(_token);
        protocolFeeRecipient = _feeRecipient;
    }

    /// @notice Fallback to receive ETH
    receive() external payable {}

    /// @notice Create a new token with custom metadata
    function createToken(string memory name, string memory symbol, string memory uri)
        external
        returns (uint256 tokenId)
    {
        tokenId = token.create(name, symbol, uri, address(this), 0);
        tokenExists[tokenId] = true;
        allTokenIds.push(tokenId);

        tokenMetadata[tokenId] = TokenMetadata({
            name: name,
            symbol: symbol,
            uri: uri,
            tokenId: tokenId,
            reserve: 0,
            totalSupply: 0,
            creator: msg.sender
        });

        emit TokenCreated(tokenId, name, symbol, msg.sender);
    }

    /// @notice Get the current price to mint 1 token (based on supply)
    function getPrice(uint256 tokenId) public view returns (uint256) {
        require(tokenExists[tokenId], "Token doesn't exist");
        uint256 supply = token.totalSupply(tokenId);
        return BASE_PRICE + SLOPE * supply;
    }

    /// @notice Mint tokens by sending ETH. Calculates how many tokens can be bought using bonding curve.
    /// @dev Uses quadratic root formula to find max affordable tokens under the curve.
    function mint(uint256 tokenId) external payable nonReentrant {
        require(tokenExists[tokenId], "Invalid token");
        require(msg.value > 0, "No ETH sent");

        TokenMetadata storage meta = tokenMetadata[tokenId];
        uint256 supply = meta.totalSupply;

        // Solve: cost = ax^2 + bx for max x
        uint256 a = SLOPE / 2;
        uint256 b = BASE_PRICE + SLOPE * supply - a;
        uint256 c = msg.value;

        uint256 discriminant = b * b + 4 * a * c;
        uint256 sqrtDiscriminant = sqrt(discriminant);
        uint256 amountToMint = sqrtDiscriminant > b ? (sqrtDiscriminant - b) / (2 * a) : 0;

        require(amountToMint > 0, "Not enough ETH to mint any tokens");
        require(amountToMint <= MAX_MINT_PER_TRANSACTION, "Mint amount exceeds limit");

        // Calculate exact ETH cost using arithmetic series
        uint256 cost = amountToMint * (BASE_PRICE + SLOPE * supply) + (SLOPE * amountToMint * (amountToMint - 1)) / 2;
        // Split 1% fee from total cost
        uint256 fee = (cost * FEE_BPS) / FEE_DENOMINATOR;
        uint256 netCost = cost - fee;

        // Split fee: half to creator, half to protocol
        uint256 creatorFee = fee / 2;
        uint256 protocolFee = fee - creatorFee; // handles odd values safely

        address creator = meta.creator;
        if (creatorFee > 0 && creator != address(0)) {
            (bool creatorPaid,) = payable(creator).call{value: creatorFee}("");
            require(creatorPaid, "Creator fee failed");
        }
        if (protocolFee > 0) {
            (bool protocolPaid,) = payable(protocolFeeRecipient).call{value: protocolFee}("");
            require(protocolPaid, "Protocol fee failed");
        }
        token.mint(tokenId, amountToMint);
        token.transfer(msg.sender, tokenId, amountToMint);

        meta.reserve += netCost;
        meta.totalSupply += amountToMint;

        if (msg.value > cost) {
            (bool sent,) = payable(msg.sender).call{value: msg.value - cost}("");
            require(sent, "Refund failed");
        }

        emit Minted(msg.sender, tokenId, amountToMint, cost, meta.reserve, meta.totalSupply);
    }

    /// @notice Burn tokens to redeem ETH based on bonding curve refund
    function burn(uint256 tokenId, uint256 amount) external nonReentrant {
        require(tokenExists[tokenId], "Invalid token");
        require(amount > 0, "Nothing to burn");

        TokenMetadata storage meta = tokenMetadata[tokenId];
        uint256 supply = meta.totalSupply;
        uint256 reserve = meta.reserve;

        require(supply >= amount, "Not enough supply");

        uint256 refund = amount * BASE_PRICE + (SLOPE * amount * (2 * supply - amount - 1)) / 2;
        require(reserve >= refund, "Not enough reserve");
        meta.reserve -= refund;
        meta.totalSupply -= amount;

        token.transferFrom(msg.sender, address(this), tokenId, amount);
        token.burn(tokenId, amount);

        (bool sent,) = payable(msg.sender).call{value: refund}("");
        require(sent, "Failed to send refund");

        emit Burned(msg.sender, tokenId, amount, refund, meta.reserve, meta.totalSupply);
    }

    /// @notice Returns total ETH reserve backing a specific token
    function getReserve(uint256 tokenId) external view returns (uint256) {
        return tokenMetadata[tokenId].reserve;
    }

    /// @notice View the refund amount for burning a given number of tokens
    function getValueOf(uint256 tokenId, uint256 amount) external view returns (uint256 value) {
        require(tokenExists[tokenId], "Invalid token");
        uint256 supply = tokenMetadata[tokenId].totalSupply;
        require(supply >= amount, "Not enough supply");

        value = amount * BASE_PRICE + SLOPE * (amount * (supply - 1) - (amount * (amount - 1)) / 2);
    }

    /// @notice Returns all token IDs ever created
    function getAllTokenIds() external view returns (uint256[] memory) {
        return allTokenIds;
    }

    /// @notice Get metadata for a batch of tokens for use in frontend or explorer
    function getTokenMetadataRange(uint256 start, uint256 count) external view returns (TokenMetadata[] memory) {
        uint256 len = allTokenIds.length;
        require(start < len, "Start index out of bounds");

        uint256 end = start + count;
        if (end > len) {
            end = len;
        }

        TokenMetadata[] memory metadataList = new TokenMetadata[](end - start);

        for (uint256 i = start; i < end; i++) {
            uint256 tokenId = allTokenIds[i];
            TokenMetadata storage meta = tokenMetadata[tokenId];

            metadataList[i - start] = TokenMetadata({
                name: meta.name,
                symbol: meta.symbol,
                uri: meta.uri,
                tokenId: meta.tokenId,
                reserve: meta.reserve,
                totalSupply: meta.totalSupply,
                creator: meta.creator
            });
        }

        return metadataList;
    }

    /// @dev Grabs metadata for a specific token
    function getTokenMetadata(uint256 tokenId) public view returns (TokenMetadata memory metadata) {
        metadata = tokenMetadata[tokenId];
    }

    /// @dev Updates the fee recipient
    function changeProtocolFeeRecipient(address newRecipient) external {
        require(msg.sender == protocolFeeRecipient, "Only the current recipient can call this function");
        address currentRecipient = protocolFeeRecipient;
        protocolFeeRecipient = newRecipient;
        emit ProtocolFeeRecipientChanged(currentRecipient, newRecipient);
    }

    /// @dev Integer square root using the Babylonian method
    function sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}
