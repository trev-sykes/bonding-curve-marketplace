// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

error OnlyExternal();
error Unauthorized();
error InvalidMetadata();
error DeploymentFailed();

/// @title ERC6909 Multi-Token Standard (modified)
/// @notice A flexible multi-token implementation with metadata and advanced access control.
/// @dev Inspired by ERC1155 and ERC20, allows fungible tokens by `id`.

contract ERC6909 {
    mapping(address => uint256) public nonces; // For future meta-transactions or permit logic
    address public minter;

    mapping(uint256 => string) public name; // Token name by id
    mapping(uint256 => string) public symbol; // Token symbol by id
    mapping(uint256 => string) public tokenURI; // Metadata URI per token id
    mapping(uint256 => uint256) public totalSupply; // Total supply per token id

    // id => owner => balance
    mapping(uint256 => mapping(address => uint256)) private _balances;

    // owner => operator => approved
    mapping(address => mapping(address => bool)) private _operatorApprovals;

    // owner => spender => id => allowance
    mapping(address => mapping(address => mapping(uint256 => uint256))) private _allowances;

    event Transfer(address indexed operator, address indexed from, address indexed to, uint256 id, uint256 amount);
    event OperatorSet(address indexed owner, address indexed operator, bool approved);
    event Approval(address indexed owner, address indexed spender, uint256 indexed id, uint256 amount);

    modifier onlyMinter() {
        require(msg.sender == minter, "Only minter can mint");
        _;
    }

    /// @notice Returns balance of `owner` for token `id`
    function balanceOf(address owner, uint256 id) public view returns (uint256) {
        return _balances[id][owner];
    }

    /// @notice Returns remaining allowance `spender` has from `owner` for token `id`
    function allowance(address owner, address spender, uint256 id) public view returns (uint256) {
        return _allowances[owner][spender][id];
    }

    /// @notice Checks if `operator` is authorized to manage all tokens of `owner`
    function isOperator(address owner, address operator) public view returns (bool) {
        if (operator == address(this)) return true;
        return _operatorApprovals[owner][operator];
    }

    /// @notice Set or revoke operator approval for msg.sender
    function setOperator(address operator, bool approved) public returns (bool) {
        _operatorApprovals[msg.sender][operator] = approved;
        emit OperatorSet(msg.sender, operator, approved);
        return true;
    }

    /// @notice Approve `spender` to spend `amount` of token `id` on behalf of msg.sender
    function approve(address spender, uint256 id, uint256 amount) public returns (bool) {
        _allowances[msg.sender][spender][id] = amount;
        emit Approval(msg.sender, spender, id, amount);
        return true;
    }

    /// @notice Transfer `amount` of token `id` to `to` from msg.sender
    function transfer(address to, uint256 id, uint256 amount) public returns (bool) {
        return _transfer(msg.sender, to, id, amount);
    }

    /// @notice Transfer `amount` of token `id` from `from` to `to`, respecting allowance/operator status
    function transferFrom(address from, address to, uint256 id, uint256 amount) public returns (bool) {
        if (msg.sender != from && !_operatorApprovals[from][msg.sender]) {
            uint256 allowed = _allowances[from][msg.sender][id];
            if (allowed != type(uint256).max) {
                require(allowed >= amount, "ERC6909: insufficient allowance");
                _allowances[from][msg.sender][id] = allowed - amount;
            }
        }
        return _transfer(from, to, id, amount);
    }

    /// @notice Low-level transfer with custom access (e.g., contract itself or an operator)
    function selfTransfer(address from, address to, uint256 id, uint256 amount) external returns (bool) {
        require(
            msg.sender == address(this) || _operatorApprovals[from][msg.sender],
            "ERC6909: caller is not token owner or operator"
        );
        require(_balances[id][from] >= amount, "ERC6909: insufficient balance");

        _balances[id][from] -= amount;
        _balances[id][to] += amount;

        emit Transfer(msg.sender, from, to, id, amount);
        return true;
    }

    /// @notice Mint new tokens of `id` to msg.sender
    function mint(uint256 id, uint256 amount) public onlyMinter returns (bool) {
        _mint(msg.sender, id, amount);
        return true;
    }

    /// @notice Burn `amount` of token `id` from msg.sender
    function burn(uint256 id, uint256 amount) public onlyMinter returns (bool) {
        _burn(msg.sender, id, amount);
        return true;
    }

    /// @notice Create a new token type with initial metadata and optional supply
    function create(
        string memory _name,
        string memory _symbol,
        string memory _tokenURI,
        address initialOwner,
        uint256 initialSupply
    ) public returns (uint256) {
        uint256 id = uint256(keccak256(abi.encodePacked(_name, _symbol, block.timestamp, msg.sender)));

        name[id] = _name;
        symbol[id] = _symbol;
        tokenURI[id] = _tokenURI;

        if (initialSupply > 0) {
            _mint(initialOwner, id, initialSupply);
        }

        return id;
    }

    /// @notice Helper to read reserves for two token IDs for an account
    function getReserves(uint256 idA, uint256 idB, address account)
        external
        view
        returns (uint256 reserveA, uint256 reserveB)
    {
        reserveA = _balances[idA][account];
        reserveB = _balances[idB][account];
    }

    function setMinter(address _minter) external {
        require(minter == address(0), "Minter already initialized");
        minter = _minter;
    }
    // --- Internal logic ---

    function _transfer(address from, address to, uint256 id, uint256 amount) internal returns (bool) {
        require(from != address(0), "ERC6909: transfer from zero address");
        require(to != address(0), "ERC6909: transfer to zero address");

        uint256 fromBalance = _balances[id][from];
        require(fromBalance >= amount, "ERC6909: insufficient balance");

        _balances[id][from] = fromBalance - amount;
        _balances[id][to] += amount;

        emit Transfer(msg.sender, from, to, id, amount);
        return true;
    }

    function _mint(address to, uint256 id, uint256 amount) internal {
        require(to != address(0), "ERC6909: mint to zero address");

        totalSupply[id] += amount;
        _balances[id][to] += amount;

        emit Transfer(msg.sender, address(0), to, id, amount);
    }

    function _burn(address from, uint256 id, uint256 amount) internal {
        require(from != address(0), "ERC6909: burn from zero address");

        uint256 fromBalance = _balances[id][from];
        require(fromBalance >= amount, "ERC6909: insufficient balance");

        _balances[id][from] = fromBalance - amount;
        totalSupply[id] -= amount;

        emit Transfer(msg.sender, from, address(0), id, amount);
    }
}
/// @title ERC6909 Token Wrapper
/// @notice A compatibility layer to expose an ERC6909 token as a traditional ERC20-like interface

contract Token {
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Transfer(address indexed from, address indexed to, uint256 value);

    uint256 public constant decimals = 18;
    address immutable coins = msg.sender; // Points to ERC6909 manager contract

    constructor() payable {}

    /// @notice Token name (from ERC6909)
    function name() public view returns (string memory) {
        return ERC6909(coins).name(uint160(address(this)));
    }

    /// @notice Token symbol (from ERC6909)
    function symbol() public view returns (string memory) {
        return ERC6909(coins).symbol(uint160(address(this)));
    }

    /// @notice Returns total supply of this token
    function totalSupply() public view returns (uint256) {
        return ERC6909(coins).totalSupply(uint160(address(this)));
    }

    /// @notice Returns token balance of `owner`
    function balanceOf(address owner) public view returns (uint256) {
        return ERC6909(coins).balanceOf(owner, uint160(address(this)));
    }

    /// @notice Returns allowance from `owner` to `spender`
    function allowance(address owner, address spender) public view returns (uint256) {
        if (ERC6909(coins).isOperator(owner, spender)) return type(uint256).max;
        return ERC6909(coins).allowance(owner, spender, uint160(address(this)));
    }

    /// @notice Transfer tokens to `to`
    function transfer(address to, uint256 amount) public returns (bool) {
        emit Transfer(msg.sender, to, amount);
        return ERC6909(coins).transferFrom(msg.sender, to, uint160(address(this)), amount);
    }

    /// @notice Transfer tokens on behalf of `from`
    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        emit Transfer(from, to, amount);
        return ERC6909(coins).transferFrom(from, to, uint160(address(this)), amount);
    }
}
