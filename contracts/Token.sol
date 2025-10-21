pragma solidity 0.7.0;

import "./IERC20.sol";
import "./IMintableToken.sol";
import "./IDividends.sol";
import "./SafeMath.sol";

contract Token is IERC20, IMintableToken, IDividends {
    // ------------------------------------------ //
    // ----- BEGIN: DO NOT EDIT THIS SECTION ---- //
    // ------------------------------------------ //
    using SafeMath for uint256;
    uint256 public totalSupply;
    uint256 public decimals = 18;
    string public name = "Test token";
    string public symbol = "TEST";
    mapping(address => uint256) public balanceOf;
    // ------------------------------------------ //
    // ----- END: DO NOT EDIT THIS SECTION ------ //
    // ------------------------------------------ //

    mapping(address => mapping(address => uint256)) private allowances;
    address[] private holders;
    mapping(address => uint256) private holderIndex;
    // Dividends stay with the address even after selling tokens
    mapping(address => uint256) private withdrawableDividends;
    bool private locked;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(
        address indexed owner,
        address indexed spender,
        uint256 value
    );

    function _addHolder(address account) internal {
        if (holderIndex[account] == 0 && account != address(0)) {
            holders.push(account);
            holderIndex[account] = holders.length;
        }
    }

    // Efficient holder tracking
    // Swap with last element and pop - O(1) instead of O(n)
    function _removeHolder(address account) internal {
        uint256 index = holderIndex[account];
        if (index > 0) {
            uint256 lastIndex = holders.length;
            if (index != lastIndex) {
                address lastHolder = holders[lastIndex - 1];
                holders[index - 1] = lastHolder;
                holderIndex[lastHolder] = index;
            }
            holders.pop();
            holderIndex[account] = 0;
        }
    }

    function _transfer(address from, address to, uint256 value) internal {
        require(from != address(0), "Transfer from zero address");
        require(to != address(0), "Transfer to zero address");
        require(balanceOf[from] >= value, "Insufficient balance");

        balanceOf[from] = balanceOf[from].sub(value);
        balanceOf[to] = balanceOf[to].add(value);

        if (balanceOf[from] == 0) {
            _removeHolder(from);
        }
        if (value > 0 && balanceOf[to] == value) {
            _addHolder(to);
        }

        emit Transfer(from, to, value);
    }

    function allowance(
        address owner,
        address spender
    ) external view override returns (uint256) {
        return allowances[owner][spender];
    }

    function transfer(
        address to,
        uint256 value
    ) external override returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(
        address spender,
        uint256 value
    ) external override returns (bool) {
        require(spender != address(0), "Approve to zero address");
        allowances[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(
        address from,
        address to,
        uint256 value
    ) external override returns (bool) {
        require(
            allowances[from][msg.sender] >= value,
            "Insufficient allowance"
        );
        allowances[from][msg.sender] = allowances[from][msg.sender].sub(value);
        _transfer(from, to, value);
        return true;
    }

    // Users deposit ETH and mint tokens 1:1 ratio, like Wrapped ETH
    function mint() external payable override {
        require(msg.value > 0, "Must send ETH");

        bool isNewHolder = balanceOf[msg.sender] == 0;

        balanceOf[msg.sender] = balanceOf[msg.sender].add(msg.value);
        totalSupply = totalSupply.add(msg.value);

        if (isNewHolder) {
            _addHolder(msg.sender);
        }

        emit Transfer(address(0), msg.sender, msg.value);
    }

    // Burn tokens to get ETH back
    function burn(address payable dest) external override {
        uint256 amount = balanceOf[msg.sender];
        require(amount > 0, "No balance to burn");
        require(!locked, "Reentrancy protection");

        locked = true;
        balanceOf[msg.sender] = 0;
        totalSupply = totalSupply.sub(amount);
        _removeHolder(msg.sender);

        emit Transfer(msg.sender, address(0), amount);

        (bool success, ) = dest.call{value: amount}("");
        require(success, "ETH transfer failed");
        locked = false;
    }

    function getNumTokenHolders() external view override returns (uint256) {
        return holders.length;
    }

    function getTokenHolder(
        uint256 index
    ) external view override returns (address) {
        if (index == 0 || index > holders.length) {
            return address(0);
        }
        return holders[index - 1];
    }

    // Loop through holders and distribute proportionally
    function recordDividend() external payable override {
        require(msg.value > 0, "Must send ETH");

        uint256 holdersLength = holders.length;
        uint256 supply = totalSupply;

        for (uint256 i = 0; i < holdersLength; i++) {
            address holder = holders[i];
            uint256 balance = balanceOf[holder];
            uint256 dividend = balance.mul(msg.value).div(supply);
            withdrawableDividends[holder] = withdrawableDividends[holder].add(
                dividend
            );
        }
    }

    function getWithdrawableDividend(
        address payee
    ) external view override returns (uint256) {
        return withdrawableDividends[payee];
    }

    function withdrawDividend(address payable dest) external override {
        uint256 amount = withdrawableDividends[msg.sender];
        require(amount > 0, "No dividends to withdraw");
        require(!locked, "Reentrancy protection");

        locked = true;
        withdrawableDividends[msg.sender] = 0;

        (bool success, ) = dest.call{value: amount}("");
        require(success, "ETH transfer failed");
        locked = false;
    }
}
