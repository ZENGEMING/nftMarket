// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (last updated v5.4.0) (token/ERC721/ERC721.sol)

pragma solidity ^0.8.24;

import {IERC721} from "./IERC721.sol";
import {IERC721Metadata} from "./extensions/IERC721Metadata.sol";
import {ERC721Utils} from "./utils/ERC721Utils.sol";
import {Context} from "../../utils/Context.sol";
import {Strings} from "../../utils/Strings.sol";
import {IERC165, ERC165} from "../../utils/introspection/ERC165.sol";
import {IERC721Errors} from "../../interfaces/draft-IERC6093.sol";

/**
 * @dev ERC-721 非同质化代币标准的实现
 * 包括元数据扩展，但不包括可枚举扩展
 * 可枚举扩展可作为 {ERC721Enumerable} 单独使用
 * 
 * ERC-721 标准定义了非同质化代币的基本接口，每个代币都有唯一的标识符
 * 这个合约实现了代币的铸造、转移、授权等核心功能
 */
abstract contract ERC721 is Context, ERC165, IERC721, IERC721Metadata, IERC721Errors {
    using Strings for uint256; // 使用Strings库来处理uint256到string的转换

    // ==================== 状态变量 ====================
    
    // 代币集合名称，例如 "My NFT Collection"
    string private _name;

    // 代币符号，例如 "MNFT"
    string private _symbol;

    // 代币ID到所有者地址的映射
    // tokenId => owner address
    mapping(uint256 tokenId => address) private _owners;

    // 地址到拥有代币数量的映射
    // owner address => number of tokens owned
    mapping(address owner => uint256) private _balances;

    // 代币ID到被授权地址的映射
    // tokenId => approved address (可以转移特定代币的地址)
    mapping(uint256 tokenId => address) private _tokenApprovals;

    // 所有者到操作者的授权映射
    // owner => operator => approved (操作者可以管理所有者的所有代币)
    mapping(address owner => mapping(address operator => bool)) private _operatorApprovals;

    // ==================== 构造函数 ====================
    
    /**
     * @dev 通过设置代币集合的 `name` 和 `symbol` 来初始化合约
     * @param name_ 代币集合名称
     * @param symbol_ 代币符号
     */
    constructor(string memory name_, string memory symbol_) {
        _name = name_;
        _symbol = symbol_;
    }

    // ==================== 接口支持检查 ====================
    
    /// @inheritdoc IERC165
    /**
     * @dev 检查合约是否支持指定的接口
     * @param interfaceId 接口标识符
     * @return 是否支持该接口
     */
    function supportsInterface(bytes4 interfaceId) public view virtual override(ERC165, IERC165) returns (bool) {
        return
            interfaceId == type(IERC721).interfaceId ||           // 支持ERC721接口
            interfaceId == type(IERC721Metadata).interfaceId ||   // 支持ERC721Metadata接口
            super.supportsInterface(interfaceId);                 // 支持父合约的接口
    }

    // ==================== ERC721 核心功能 ====================
    
    /// @inheritdoc IERC721
    /**
     * @dev 返回指定地址拥有的代币数量
     * @param owner 要查询的地址
     * @return 该地址拥有的代币数量
     */
    function balanceOf(address owner) public view virtual returns (uint256) {
        if (owner == address(0)) {
            revert ERC721InvalidOwner(address(0)); // 零地址不能拥有代币
        }
        return _balances[owner];
    }

    /// @inheritdoc IERC721
    /**
     * @dev 返回指定代币ID的所有者地址
     * @param tokenId 代币ID
     * @return 代币所有者的地址
     */
    function ownerOf(uint256 tokenId) public view virtual returns (address) {
        return _requireOwned(tokenId); // 要求代币必须存在
    }

    // ==================== ERC721Metadata 功能 ====================
    
    /// @inheritdoc IERC721Metadata
    /**
     * @dev 返回代币集合的名称
     * @return 代币集合名称
     */
    function name() public view virtual returns (string memory) {
        return _name;
    }

    /// @inheritdoc IERC721Metadata
    /**
     * @dev 返回代币集合的符号
     * @return 代币集合符号
     */
    function symbol() public view virtual returns (string memory) {
        return _symbol;
    }

    /// @inheritdoc IERC721Metadata
    /**
     * @dev 返回指定代币的URI，用于获取代币元数据
     * @param tokenId 代币ID
     * @return 代币的URI字符串
     */
    function tokenURI(uint256 tokenId) public view virtual returns (string memory) {
        _requireOwned(tokenId); // 确保代币存在

        string memory baseURI = _baseURI(); // 获取基础URI
        // 如果设置了基础URI，则拼接代币ID；否则返回空字符串
        return bytes(baseURI).length > 0 ? string.concat(baseURI, tokenId.toString()) : "";
    }

    /**
     * @dev 计算 {tokenURI} 的基础URI
     * 如果设置了基础URI，每个代币的URI将是 `baseURI` 和 `tokenId` 的连接
     * 默认为空，可以在子合约中重写
     * @return 基础URI字符串
     */
    function _baseURI() internal view virtual returns (string memory) {
        return "";
    }

    // ==================== 授权管理 ====================
    
    /// @inheritdoc IERC721
    /**
     * @dev 授权指定地址转移特定代币
     * @param to 被授权的地址
     * @param tokenId 代币ID
     */
    function approve(address to, uint256 tokenId) public virtual {
        _approve(to, tokenId, _msgSender()); // 调用内部授权函数
    }

    /// @inheritdoc IERC721
    /**
     * @dev 获取指定代币的被授权地址
     * @param tokenId 代币ID
     * @return 被授权转移该代币的地址
     */
    function getApproved(uint256 tokenId) public view virtual returns (address) {
        _requireOwned(tokenId); // 确保代币存在
        return _getApproved(tokenId);
    }

    /// @inheritdoc IERC721
    /**
     * @dev 设置或撤销操作者对所有者所有代币的授权
     * @param operator 操作者地址
     * @param approved 是否授权
     */
    function setApprovalForAll(address operator, bool approved) public virtual {
        _setApprovalForAll(_msgSender(), operator, approved);
    }

    /// @inheritdoc IERC721
    /**
     * @dev 检查操作者是否被授权管理所有者的所有代币
     * @param owner 所有者地址
     * @param operator 操作者地址
     * @return 是否被授权
     */
    function isApprovedForAll(address owner, address operator) public view virtual returns (bool) {
        return _operatorApprovals[owner][operator];
    }

    // ==================== 代币转移 ====================
    
    /// @inheritdoc IERC721
    /**
     * @dev 转移代币（不安全版本）
     * @param from 发送方地址
     * @param to 接收方地址
     * @param tokenId 代币ID
     */
    function transferFrom(address from, address to, uint256 tokenId) public virtual {
        if (to == address(0)) {
            revert ERC721InvalidReceiver(address(0)); // 不能转移到零地址
        }
        // 设置 "auth" 参数启用 `_isAuthorized` 检查，验证代币存在
        // 因此不需要在这里验证返回值不为0
        address previousOwner = _update(to, tokenId, _msgSender());
        if (previousOwner != from) {
            revert ERC721IncorrectOwner(from, tokenId, previousOwner);
        }
    }

    /// @inheritdoc IERC721
    /**
     * @dev 安全转移代币（默认版本）
     * @param from 发送方地址
     * @param to 接收方地址
     * @param tokenId 代币ID
     */
    function safeTransferFrom(address from, address to, uint256 tokenId) public {
        safeTransferFrom(from, to, tokenId, "");
    }

    /// @inheritdoc IERC721
    /**
     * @dev 安全转移代币（带数据版本）
     * @param from 发送方地址
     * @param to 接收方地址
     * @param tokenId 代币ID
     * @param data 附加数据
     */
    function safeTransferFrom(address from, address to, uint256 tokenId, bytes memory data) public virtual {
        transferFrom(from, to, tokenId); // 先执行转移
        // 检查接收方是否实现了ERC721Receiver接口
        ERC721Utils.checkOnERC721Received(_msgSender(), from, to, tokenId, data);
    }

    // ==================== 内部查询函数 ====================
    
    /**
     * @dev 返回 `tokenId` 的所有者。如果代币不存在，不返回错误
     * 
     * 重要提示：任何重写此函数以添加不被核心ERC-721逻辑跟踪的代币所有权的重写
     * 必须与使用 {_increaseBalance} 匹配，以保持余额与所有权一致。
     * 要保留的不变量是，对于任何地址 `a`，`balanceOf(a)` 返回的值
     * 必须等于 `_ownerOf(tokenId)` 为 `a` 的代币数量。
     * @param tokenId 代币ID
     * @return 代币所有者地址
     */
    function _ownerOf(uint256 tokenId) internal view virtual returns (address) {
        return _owners[tokenId];
    }

    /**
     * @dev 返回 `tokenId` 的被授权地址。如果代币未铸造，返回0
     * @param tokenId 代币ID
     * @return 被授权地址
     */
    function _getApproved(uint256 tokenId) internal view virtual returns (address) {
        return _tokenApprovals[tokenId];
    }

    /**
     * @dev 返回 `spender` 是否被允许管理 `owner` 的代币，或特定的 `tokenId`
     * （忽略它是否由 `owner` 拥有）
     *
     * 警告：此函数假设 `owner` 是 `tokenId` 的实际所有者，不验证此假设
     * @param owner 所有者地址
     * @param spender 支出者地址
     * @param tokenId 代币ID
     * @return 是否被授权
     */
    function _isAuthorized(address owner, address spender, uint256 tokenId) internal view virtual returns (bool) {
        return
            spender != address(0) && // 支出者不能是零地址
            (owner == spender || // 所有者可以操作自己的代币
             isApprovedForAll(owner, spender) || // 或者操作者被授权管理所有代币
             _getApproved(tokenId) == spender); // 或者操作者被授权管理特定代币
    }

    /**
     * @dev 检查 `spender` 是否可以操作 `tokenId`，假设提供的 `owner` 是实际所有者
     * 如果以下情况之一发生，则回滚：
     * - `spender` 没有来自 `owner` 对 `tokenId` 的授权
     * - `spender` 没有授权管理 `owner` 的所有资产
     *
     * 警告：此函数假设 `owner` 是 `tokenId` 的实际所有者，不验证此假设
     * @param owner 所有者地址
     * @param spender 支出者地址
     * @param tokenId 代币ID
     */
    function _checkAuthorized(address owner, address spender, uint256 tokenId) internal view virtual {
        if (!_isAuthorized(owner, spender, tokenId)) {
            if (owner == address(0)) {
                revert ERC721NonexistentToken(tokenId); // 代币不存在
            } else {
                revert ERC721InsufficientApproval(spender, tokenId); // 授权不足
            }
        }
    }

    // ==================== 余额管理 ====================
    
    /**
     * @dev 对余额的不安全写入访问，由使用 {ownerOf} 重写"铸造"代币的扩展使用
     *
     * 注意：值限制为 type(uint128).max。这可以防止 _balance 溢出。
     * 当这些增量限制为 uint128 值时，uint256 从增量溢出是不现实的。
     *
     * 警告：使用此函数增加账户余额通常与重写 {_ownerOf} 函数配对，
     * 以解析相应代币的所有权，使余额和所有权保持一致
     * @param account 账户地址
     * @param value 要增加的值
     */
    function _increaseBalance(address account, uint128 value) internal virtual {
        unchecked {
            _balances[account] += value; // 增加余额
        }
    }

    // ==================== 代币更新 ====================
    
    /**
     * @dev 将 `tokenId` 从其当前所有者转移到 `to`，或者如果当前所有者（或 `to`）是零地址，
     * 则铸造（或销毁）。返回更新前 `tokenId` 的所有者。
     *
     * `auth` 参数是可选的。如果传递的值不为0，则此函数将检查 `auth` 是代币的所有者，
     * 或被授权操作代币（由所有者）。
     *
     * 发出 {Transfer} 事件。
     *
     * 注意：如果以跟踪余额的方式重写此函数，请参见 {_increaseBalance}
     * @param to 接收方地址
     * @param tokenId 代币ID
     * @param auth 授权地址
     * @return 更新前的所有者地址
     */
    function _update(address to, uint256 tokenId, address auth) internal virtual returns (address) {
        address from = _ownerOf(tokenId); // 获取当前所有者

        // 执行（可选）操作者检查
        if (auth != address(0)) {
            _checkAuthorized(from, auth, tokenId);
        }

        // 执行更新
        if (from != address(0)) {
            // 清除授权。无需重新授权或发出Approval事件
            _approve(address(0), tokenId, address(0), false);

            unchecked {
                _balances[from] -= 1; // 减少发送方余额
            }
        }

        if (to != address(0)) {
            unchecked {
                _balances[to] += 1; // 增加接收方余额
            }
        }

        _owners[tokenId] = to; // 更新代币所有者

        emit Transfer(from, to, tokenId); // 发出转移事件

        return from; // 返回更新前的所有者
    }

    // ==================== 代币铸造 ====================
    
    /**
     * @dev 铸造 `tokenId` 并将其转移给 `to`
     *
     * 警告：不推荐使用此方法，尽可能使用 {_safeMint}
     *
     * 要求：
     * - `tokenId` 必须不存在
     * - `to` 不能是零地址
     *
     * 发出 {Transfer} 事件
     * @param to 接收方地址
     * @param tokenId 代币ID
     */
    function _mint(address to, uint256 tokenId) internal {
        if (to == address(0)) {
            revert ERC721InvalidReceiver(address(0)); // 不能铸造给零地址
        }
        address previousOwner = _update(to, tokenId, address(0)); // 更新代币状态
        if (previousOwner != address(0)) {
            revert ERC721InvalidSender(address(0)); // 新铸造的代币不应该有前一个所有者
        }
    }

    /**
     * @dev 铸造 `tokenId`，将其转移给 `to` 并检查 `to` 的接受
     *
     * 要求：
     * - `tokenId` 必须不存在
     * - 如果 `to` 引用智能合约，它必须实现 {IERC721Receiver-onERC721Received}，
     *   在安全转移时调用
     *
     * 发出 {Transfer} 事件
     * @param to 接收方地址
     * @param tokenId 代币ID
     */
    function _safeMint(address to, uint256 tokenId) internal {
        _safeMint(to, tokenId, "");
    }

    /**
     * @dev 与 {xref-ERC721-_safeMint-address-uint256-}[`_safeMint`] 相同，
     * 但有一个额外的 `data` 参数，在调用 {IERC721Receiver-onERC721Received} 时转发给合约接收者
     * @param to 接收方地址
     * @param tokenId 代币ID
     * @param data 附加数据
     */
    function _safeMint(address to, uint256 tokenId, bytes memory data) internal virtual {
        _mint(to, tokenId); // 先铸造代币
        // 检查接收方是否实现了ERC721Receiver接口
        ERC721Utils.checkOnERC721Received(_msgSender(), address(0), to, tokenId, data);
    }

    // ==================== 代币销毁 ====================
    
    /**
     * @dev 销毁 `tokenId`
     * 销毁代币时清除授权
     * 这是一个不检查发送者是否被授权操作代币的内部函数
     *
     * 要求：
     * - `tokenId` 必须存在
     *
     * 发出 {Transfer} 事件
     * @param tokenId 代币ID
     */
    function _burn(uint256 tokenId) internal {
        address previousOwner = _update(address(0), tokenId, address(0)); // 将所有者设置为零地址
        if (previousOwner == address(0)) {
            revert ERC721NonexistentToken(tokenId); // 代币不存在
        }
    }

    // ==================== 内部转移函数 ====================
    
    /**
     * @dev 将 `tokenId` 从 `from` 转移给 `to`
     * 与 {transferFrom} 相反，这对 msg.sender 没有限制
     *
     * 要求：
     * - `to` 不能是零地址
     * - `tokenId` 代币必须由 `from` 拥有
     *
     * 发出 {Transfer} 事件
     * @param from 发送方地址
     * @param to 接收方地址
     * @param tokenId 代币ID
     */
    function _transfer(address from, address to, uint256 tokenId) internal {
        if (to == address(0)) {
            revert ERC721InvalidReceiver(address(0)); // 不能转移到零地址
        }
        address previousOwner = _update(to, tokenId, address(0)); // 更新代币状态
        if (previousOwner == address(0)) {
            revert ERC721NonexistentToken(tokenId); // 代币不存在
        } else if (previousOwner != from) {
            revert ERC721IncorrectOwner(from, tokenId, previousOwner); // 所有者不正确
        }
    }

    /**
     * @dev 安全地将 `tokenId` 代币从 `from` 转移给 `to`，
     * 检查合约接收者是否了解ERC-721标准，防止代币被永久锁定
     * `data` 是附加数据，它没有指定格式，在调用 `to` 时发送
     *
     * 这个内部函数类似于 {safeTransferFrom}，它调用接收者上的
     * {IERC721Receiver-onERC721Received}，可用于实现执行代币转移的替代机制，
     * 例如基于签名的机制
     *
     * 要求：
     * - `tokenId` 代币必须存在并由 `from` 拥有
     * - `to` 不能是零地址
     * - `from` 不能是零地址
     * - 如果 `to` 引用智能合约，它必须实现 {IERC721Receiver-onERC721Received}，
     *   在安全转移时调用
     *
     * 发出 {Transfer} 事件
     * @param from 发送方地址
     * @param to 接收方地址
     * @param tokenId 代币ID
     */
    function _safeTransfer(address from, address to, uint256 tokenId) internal {
        _safeTransfer(from, to, tokenId, "");
    }

    /**
     * @dev 与 {xref-ERC721-_safeTransfer-address-address-uint256-}[`_safeTransfer`] 相同，
     * 但有一个额外的 `data` 参数，在调用 {IERC721Receiver-onERC721Received} 时转发
     * @param from 发送方地址
     * @param to 接收方地址
     * @param tokenId 代币ID
     * @param data 附加数据
     */
    function _safeTransfer(address from, address to, uint256 tokenId, bytes memory data) internal virtual {
        _transfer(from, to, tokenId); // 先执行转移
        // 检查接收方是否实现了ERC721Receiver接口
        ERC721Utils.checkOnERC721Received(_msgSender(), from, to, tokenId, data);
    }

    // ==================== 内部授权函数 ====================
    
    /**
     * @dev 授权 `to` 操作 `tokenId`
     *
     * `auth` 参数是可选的。如果传递的值不为0，则此函数将检查 `auth` 是代币的所有者，
     * 或被授权操作所有者持有的所有代币
     *
     * 发出 {Approval} 事件
     *
     * 对此逻辑的重写应该使用带有额外 `bool emitEvent` 参数的变体
     * @param to 被授权地址
     * @param tokenId 代币ID
     * @param auth 授权地址
     */
    function _approve(address to, uint256 tokenId, address auth) internal {
        _approve(to, tokenId, auth, true);
    }

    /**
     * @dev `_approve` 的变体，带有可选的标志来启用或禁用 {Approval} 事件
     * 在转移上下文中不发出事件
     * @param to 被授权地址
     * @param tokenId 代币ID
     * @param auth 授权地址
     * @param emitEvent 是否发出事件
     */
    function _approve(address to, uint256 tokenId, address auth, bool emitEvent) internal virtual {
        // 除非必要，否则避免读取所有者
        if (emitEvent || auth != address(0)) {
            address owner = _requireOwned(tokenId); // 获取代币所有者

            // 我们不使用 _isAuthorized，因为单一代币授权不应该能够调用approve
            if (auth != address(0) && owner != auth && !isApprovedForAll(owner, auth)) {
                revert ERC721InvalidApprover(auth); // 授权者无效
            }

            if (emitEvent) {
                emit Approval(owner, to, tokenId); // 发出授权事件
            }
        }

        _tokenApprovals[tokenId] = to; // 设置代币授权
    }

    /**
     * @dev 授权 `operator` 操作 `owner` 的所有代币
     *
     * 要求：
     * - operator 不能是零地址
     *
     * 发出 {ApprovalForAll} 事件
     * @param owner 所有者地址
     * @param operator 操作者地址
     * @param approved 是否授权
     */
    function _setApprovalForAll(address owner, address operator, bool approved) internal virtual {
        if (operator == address(0)) {
            revert ERC721InvalidOperator(operator); // 操作者不能是零地址
        }
        _operatorApprovals[owner][operator] = approved; // 设置操作者授权
        emit ApprovalForAll(owner, operator, approved); // 发出授权事件
    }

    // ==================== 辅助函数 ====================
    
    /**
     * @dev 如果 `tokenId` 没有当前所有者（它没有被铸造，或者它已经被销毁），则回滚
     * 返回所有者
     *
     * 对所有权逻辑的重写应该对 {_ownerOf} 进行
     * @param tokenId 代币ID
     * @return 代币所有者地址
     */
    function _requireOwned(uint256 tokenId) internal view returns (address) {
        address owner = _ownerOf(tokenId);
        if (owner == address(0)) {
            revert ERC721NonexistentToken(tokenId); // 代币不存在
        }
        return owner;
    }
}