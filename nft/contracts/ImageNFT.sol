// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
//ERC721URIStorage 主要作用是让代币URI存储
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/access/Ownable.sol";  //主要作用是让代币暂停/恢复铸造
import "@openzeppelin/contracts/utils/Pausable.sol"; //主要作用是让代币暂停/恢复铸造
//ReentrancyGuard 主要作用是防止重入攻击
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
//INFTMetadata 主要作用是让代币元数据存储
import "./interfaces/INFTMetadata.sol";
//INFTMarket 主要作用是让代币市场存储
import "./interfaces/INFTMarket.sol";

/**
 * @title ImageNFT
 * @dev 图片NFT合约，实现完整的NFT功能
 */
contract ImageNFT is ERC721, ERC721URIStorage, Ownable, Pausable, ReentrancyGuard {
    
    // ==================== 状态变量 ====================
    
    uint256  private _tokenIdCounter=0;
    
    // 基础URI，用于构建tokenURI
    string private _baseTokenURI;
    
    // 最大供应量
    uint256 public maxSupply;
    
    // 铸造价格
    uint256 public mintPrice;
    
    // 平台费用比例（基点：100 = 1%）
    uint256 public platformFeePercentage = 250; // 2.5%
    
    // 平台费用接收地址
    address public platformFeeReceiver;
    
    // 代币ID到元数据的映射
    mapping(uint256 => INFTMetadata.NFTData) private _tokenMetadata;
    
    // 代币ID到创建者的映射
    mapping(uint256 => address) private _tokenCreators;
    
    // 地址到创建代币数量的映射
    mapping(address => uint256) private _creatorTokenCounts;
    
    // 代币ID到是否被冻结的映射
    mapping(uint256 => bool) private _frozenTokens;
    
    // 是否允许公开铸造
    bool public publicMintingEnabled = false;
    
    // 白名单
    mapping(address => bool) private _whitelist;
    
    // ==================== 事件 ====================
    
    event NFTMinted(uint256 indexed tokenId, address indexed creator, string imageURI);
    event NFTBurned(uint256 indexed tokenId, address indexed owner);
    event NFTMetadataUpdated(uint256 indexed tokenId);
    event NFTRevealed(uint256 indexed tokenId);
    event NFTFrozen(uint256 indexed tokenId, address indexed owner);
    event NFTUnfrozen(uint256 indexed tokenId, address indexed owner);
    event MintPriceUpdated(uint256 newPrice);
    event MaxSupplyUpdated(uint256 newMaxSupply);
    event PlatformFeeUpdated(uint256 newFeePercentage);
    event PublicMintingToggled(bool enabled);
    event WhitelistUpdated(address indexed account, bool status);
    
    // ==================== 修饰符 ====================
    
    modifier onlyTokenOwner(uint256 tokenId) {
        require(ownerOf(tokenId) == msg.sender, "ImageNFT: caller is not token owner");
        _;
    }
    
    modifier onlyTokenCreator(uint256 tokenId) {
        require(_tokenCreators[tokenId] == msg.sender, "ImageNFT: caller is not token creator");
        _;
    }
    
    modifier tokenExists(uint256 tokenId) {
        require(ownerOf(tokenId) != address(0), "ImageNFT: token does not exist");
        _;
    }
    
    modifier notFrozen(uint256 tokenId) {
        require(!_frozenTokens[tokenId], "ImageNFT: token is frozen");
        _;
    }
    
    modifier withinSupplyLimit() {
        require(_tokenIdCounter < maxSupply, "ImageNFT: max supply reached");
        _;
    }
    
    // ==================== 构造函数 ====================
    //baseTokenURI_ 为 图片的访问的 公共路径
    constructor(
        string memory name,
        string memory symbol,
        string memory baseTokenURI_,
        uint256 maxSupply_,
        uint256 mintPrice_,
        address platformFeeReceiver_
    ) ERC721(name, symbol) Ownable(msg.sender) {
        _baseTokenURI = baseTokenURI_;
        maxSupply = maxSupply_; //明确最大供应量
        mintPrice = mintPrice_; //明确铸造价格
        platformFeeReceiver = platformFeeReceiver_; //明确平台费用接收地址
    }
    
    // ==================== 外部函数 ====================
    
    /**
     * @dev 铸造NFT（需要支付费用）
     * @param to 接收者地址
     * @param metadata NFT元数据
     */
    function mintNFT(
        address to,
        INFTMetadata.NFTData calldata metadata
    ) external payable whenNotPaused withinSupplyLimit nonReentrant {
        require(msg.value >= mintPrice, "ImageNFT: insufficient mint fee");
        require(bytes(metadata.imageURI).length > 0, "ImageNFT: image URI required");
        require(bytes(metadata.name).length > 0, "ImageNFT: name required");
        
        // 检查是否允许公开铸造
        if (!publicMintingEnabled) {
            //如果是未公开的，则检查是否在白名单中或是否是合约所有者才能铸造
            require(_whitelist[msg.sender] || msg.sender == owner(), "ImageNFT: public minting disabled");
        }
        
        uint256 tokenId = _tokenIdCounter+1;
        _tokenIdCounter++;
        
        // 设置元数据
        _tokenMetadata[tokenId] = metadata;
        //存储创建者 和 tokenID 的关系
        _tokenCreators[tokenId] = msg.sender;
        //存储创建者 创建tokenID数量 的关系
        _creatorTokenCounts[msg.sender]++;
        
        // 设置创建时间
        _tokenMetadata[tokenId].createdAt = block.timestamp;
        _tokenMetadata[tokenId].creator = msg.sender;
        
        // 铸造代币  --- 确保 to 实现了ERC721Receiver接口
        _safeMint(to, tokenId);
        
        // 设置tokenId的 代币URI
        _setTokenURI(tokenId, _buildTokenURI(tokenId));
        
        // 处理平台费用
        _handlePlatformFee(msg.value);
        
        emit NFTMinted(tokenId, msg.sender, metadata.imageURI);
    }
    
    /**
     * @dev 批量铸造NFT
     * @param to 接收者地址
     * @param metadataArray 元数据数组
     */
    function batchMintNFT(
        address to,
        INFTMetadata.NFTData[] calldata metadataArray
    ) external payable whenNotPaused nonReentrant {
        require(msg.value >= mintPrice * metadataArray.length, "ImageNFT: insufficient mint fee");
        require(metadataArray.length > 0, "ImageNFT: empty metadata array");
        require(_tokenIdCounter + metadataArray.length <= maxSupply, "ImageNFT: exceeds max supply");
        
        for (uint256 i = 0; i < metadataArray.length; i++) {
            require(bytes(metadataArray[i].imageURI).length > 0, "ImageNFT: image URI required");
            require(bytes(metadataArray[i].name).length > 0, "ImageNFT: name required");
            
            uint256 tokenId = _tokenIdCounter+1;
            _tokenIdCounter++;
            
            // 设置元数据
            _tokenMetadata[tokenId] = metadataArray[i];
            _tokenCreators[tokenId] = msg.sender;
            _creatorTokenCounts[msg.sender]++;
            
            // 设置创建时间
            _tokenMetadata[tokenId].createdAt = block.timestamp;
            _tokenMetadata[tokenId].creator = msg.sender;
            
            // 铸造代币
            _safeMint(to, tokenId);
            
            // 设置代币URI
            _setTokenURI(tokenId, _buildTokenURI(tokenId));
            
            emit NFTMinted(tokenId, msg.sender, metadataArray[i].imageURI);
        }
        
        // 处理平台费用
        _handlePlatformFee(msg.value);
    }
    
    /**
     * @dev 销毁NFT
     * @param tokenId 代币ID
     */
    function burnNFT(uint256 tokenId) external whenNotPaused {
        require(ownerOf(tokenId) == msg.sender, "ImageNFT: caller is not owner");
        //检查代币是否被冻结
        require(!_frozenTokens[tokenId], "ImageNFT: cannot burn frozen token");
        //获取代币所有者
        address tokenOwner = ownerOf(tokenId);
        //获取代币创建者
        address tokenCreator = _tokenCreators[tokenId];
        
        // 减少创建者代币计数
        if (tokenCreator != address(0)) {
            _creatorTokenCounts[tokenCreator]--;
        }
        
        // 清除元数据
        delete _tokenMetadata[tokenId];
        delete _tokenCreators[tokenId];
        delete _frozenTokens[tokenId];
        
        // 销毁代币
        _burn(tokenId);
        
        emit NFTBurned(tokenId, tokenOwner);
    }
    
    /**
     * @dev 更新NFT元数据
     * @param tokenId 代币ID
     * @param metadata 新元数据
     */
    function updateMetadata(
        uint256 tokenId,
        INFTMetadata.NFTData calldata metadata
    ) external whenNotPaused onlyTokenOwner(tokenId) notFrozen(tokenId) {
        //先判断是否已经取消, 当前用户是否是代币所有者, 代币是否被冻结
        require(bytes(metadata.imageURI).length > 0, "ImageNFT: image URI required");
        require(bytes(metadata.name).length > 0, "ImageNFT: name required");
        
        // 保留原始创建时间和创建者
        uint256 originalCreatedAt = _tokenMetadata[tokenId].createdAt;
        address originalCreator = _tokenMetadata[tokenId].creator;
        
        _tokenMetadata[tokenId] = metadata;
        _tokenMetadata[tokenId].createdAt = originalCreatedAt;
        _tokenMetadata[tokenId].creator = originalCreator;
        
        // 更新代币URI
        _setTokenURI(tokenId, _buildTokenURI(tokenId));
        
        emit NFTMetadataUpdated(tokenId);
    }
    
    /**
     * @dev 揭示NFT（显示真实元数据）
     * @param tokenId 代币ID
     */
    function revealNFT(uint256 tokenId) external whenNotPaused onlyTokenOwner(tokenId) {
        //检查代币是否已经揭示
        require(!_tokenMetadata[tokenId].isRevealed, "ImageNFT: token already revealed");
        
        _tokenMetadata[tokenId].isRevealed = true;
        
        // 更新代币URI
        _setTokenURI(tokenId, _buildTokenURI(tokenId));
        
        emit NFTRevealed(tokenId);
    }
    
    /**
     * @dev 冻结NFT（防止转移和修改）
     * @param tokenId 代币ID
     */
    function freezeNFT(uint256 tokenId) external whenNotPaused onlyTokenOwner(tokenId) {
        require(!_frozenTokens[tokenId], "ImageNFT: token already frozen");
        
        _frozenTokens[tokenId] = true;
        
        emit NFTFrozen(tokenId, msg.sender);
    }
    
    /**
     * @dev 解冻NFT
     * @param tokenId 代币ID
     */
    function unfreezeNFT(uint256 tokenId) external whenNotPaused onlyTokenOwner(tokenId) {
        require(_frozenTokens[tokenId], "ImageNFT: token not frozen");
        
        _frozenTokens[tokenId] = false;
        
        emit NFTUnfrozen(tokenId, msg.sender);
    }
    
    // ==================== 查询函数 ====================
    
    /**
     * @dev 获取NFT元数据
     * @param tokenId 代币ID
     * @return NFT元数据
     */
    function getNFTMetadata(uint256 tokenId) external view tokenExists(tokenId) returns (INFTMetadata.NFTData memory) {
        return _tokenMetadata[tokenId];
    }
    
    /**
     * @dev 获取NFT图片URI
     * @param tokenId 代币ID
     * @return 图片URI
     */
    function getImageURI(uint256 tokenId) external view tokenExists(tokenId) returns (string memory) {
        return _tokenMetadata[tokenId].imageURI;
    }
    
    /**
     * @dev 获取代币创建者
     * @param tokenId 代币ID
     * @return 创建者地址
     */
    function getTokenCreator(uint256 tokenId) external view tokenExists(tokenId) returns (address) {
        return _tokenCreators[tokenId];
    }
    
    /**
     * @dev 获取地址创建的代币数量
     * @param creator 创建者地址
     * @return 代币数量
     */
    function getCreatorTokenCount(address creator) external view returns (uint256) {
        return _creatorTokenCounts[creator];
    }
    
    /**
     * @dev 检查代币是否被冻结
     * @param tokenId 代币ID
     * @return 是否被冻结
     */
    function isTokenFrozen(uint256 tokenId) external view tokenExists(tokenId) returns (bool) {
        return _frozenTokens[tokenId];
    }
    
    /**
     * @dev 获取当前代币ID
     * @return 当前代币ID
     */
    function getCurrentTokenId() external view returns (uint256) {
        return _tokenIdCounter;
    }
    
    /**
     * @dev 获取剩余可铸造数量
     * @return 剩余数量
     */
    function getRemainingSupply() external view returns (uint256) {
        return maxSupply - _tokenIdCounter;
    }
    
    /**
     * @dev 检查地址是否在白名单中
     * @param account 地址
     * @return 是否在白名单中
     */
    function isWhitelisted(address account) external view returns (bool) {
        return _whitelist[account];
    }

    //------------------ tokenId交易 ---------------------------------

    // tokenId交易
    function transferNFT(uint256 tokenId, address to) external whenNotPaused onlyTokenOwner(tokenId) {
        //判断代币是否被冻结
        require(!_frozenTokens[tokenId], "ImageNFT: token is frozen");
        //判断接收者是否为0地址
        require(to != address(0), "ImageNFT: invalid receiver address");
        //判断tokenId是否存在
        require(ownerOf(tokenId) != address(0), "ImageNFT: token does not exist");
         
        //交易tokenId
        _transfer(msg.sender, to, tokenId);

        //emit 交易事件
        emit NFTTransferred(tokenId, msg.sender, to);
    }
  
    
    // ==================== 管理员函数 ====================
    
    /**
     * @dev 设置铸造价格
     * @param newPrice 新价格
     */
    function setMintPrice(uint256 newPrice) external onlyOwner {
        mintPrice = newPrice;
        emit MintPriceUpdated(newPrice);
    }
    
    /**
     * @dev 设置最大供应量
     * @param newMaxSupply 新最大供应量
     */
    function setMaxSupply(uint256 newMaxSupply) external onlyOwner {
        require(newMaxSupply >= _tokenIdCounter, "ImageNFT: new max supply too low");
        maxSupply = newMaxSupply;
        emit MaxSupplyUpdated(newMaxSupply);
    }
    
    /**
     * @dev 设置平台费用比例
     * @param newFeePercentage 新费用比例（基点）
     */
    function setPlatformFeePercentage(uint256 newFeePercentage) external onlyOwner {
        require(newFeePercentage <= 1000, "ImageNFT: fee too high"); // 最大10%
        platformFeePercentage = newFeePercentage;
        emit PlatformFeeUpdated(newFeePercentage);
    }
    
    /**
     * @dev 设置平台费用接收地址
     * @param newReceiver 新接收地址
     */
    function setPlatformFeeReceiver(address newReceiver) external onlyOwner {
        require(newReceiver != address(0), "ImageNFT: invalid receiver address");
        platformFeeReceiver = newReceiver;
    }
    
    /**
     * @dev 切换公开铸造状态
     */
    function togglePublicMinting() external onlyOwner {
        publicMintingEnabled = !publicMintingEnabled;
        emit PublicMintingToggled(publicMintingEnabled);
    }
    
    /**
     * @dev 添加地址到白名单
     * @param account 地址
     */
    function addToWhitelist(address account) external onlyOwner {
        _whitelist[account] = true;
        emit WhitelistUpdated(account, true);
    }
    
    /**
     * @dev 从白名单移除地址
     * @param account 地址
     */
    function removeFromWhitelist(address account) external onlyOwner {
        _whitelist[account] = false;
        emit WhitelistUpdated(account, false);
    }
    
    /**
     * @dev 批量添加地址到白名单
     * @param accounts 地址数组
     */
    function batchAddToWhitelist(address[] calldata accounts) external onlyOwner {
        for (uint256 i = 0; i < accounts.length; i++) {
            _whitelist[accounts[i]] = true;
            emit WhitelistUpdated(accounts[i], true);
        }
    }
    
    /**
     * @dev 暂停合约
     */
    function pause() external onlyOwner {
        _pause();
    }
    
    /**
     * @dev 恢复合约
     */
    function unpause() external onlyOwner {
        _unpause();
    }
    
    /**
     * @dev 提取合约余额
     */
    function withdraw() external onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "ImageNFT: no balance to withdraw");
        
        (bool success, ) = payable(owner()).call{value: balance}("");
        require(success, "ImageNFT: withdrawal failed");
    }
    
    // ==================== 内部函数 ====================
    
    /**
     * @dev 构建代币URI
     * @param tokenId 代币ID
     * @return 代币URI
     */
    function _buildTokenURI(uint256 tokenId) internal view returns (string memory) {

        //拼接baseTokenURI和tokenId 并进行abi编码
        return string(abi.encodePacked(_baseTokenURI, tokenId));
    }
    
    /**
     * @dev 处理平台费用
     * @param amount 总金额
     */
    function _handlePlatformFee(uint256 amount) internal {
        //判断平台费用比例和平台费用接收地址是否存在
        if (platformFeePercentage > 0 && platformFeeReceiver != address(0)) {
            uint256 feeAmount = (amount * platformFeePercentage) / 10000;
            if (feeAmount > 0) {
                (bool success, ) = payable(platformFeeReceiver).call{value: feeAmount}("");
                require(success, "ImageNFT: fee transfer failed");
            }
        }
    }
  
     
}
