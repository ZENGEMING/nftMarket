// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
//ERC721Holder 主要作用是让合约接收ERC721代币
import "@openzeppelin/contracts/token/ERC721/utils/ERC721Holder.sol";
import "./interfaces/INFTMarket.sol";

/**
 * @title NFTMarket
 * @dev NFT市场合约，实现NFT的买卖功能
 */
contract NFTMarket is INFTMarket, ReentrancyGuard, Ownable, Pausable, ERC721Holder {
    
    // ==================== 状态变量 ====================
    
    // NFT合约地址
    IERC721 public nftContract;
    
    // 市场费用比例（基点：100 = 1%）
    uint256 public marketFeePercentage = 250; // 2.5%
    
    // 市场费用接收地址
    address public marketFeeReceiver;
    
    // 代币ID到列表信息的映射
    mapping(uint256 => NFTListing) private _listings;
    
    // 活跃列表的代币ID数组
    uint256[] private _activeListingIds;
    
    // 代币ID到活跃列表索引的映射
    mapping(uint256 => uint256) private _listingIndexes;
    
    // 地址到上架代币数量的映射
    mapping(address => uint256) private _sellerListingCounts;
    
    // 地址到购买代币数量的映射
    mapping(address => uint256) private _buyerPurchaseCounts;
    
    // 最小上架时长（秒）
    uint256 public minListingDuration = 3600; // 1小时
    
    // 最大上架时长（秒）
    uint256 public maxListingDuration = 2592000; // 30天
    
    // ==================== 事件 ====================
    
    event NFTListed(uint256 indexed tokenId, address indexed seller, uint256 price, uint256 duration);
    event NFTSold(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 price);
    event ListingCancelled(uint256 indexed tokenId, address indexed seller);
    event ListingUpdated(uint256 indexed tokenId, uint256 newPrice);
    event MarketFeeUpdated(uint256 newFeePercentage);
    event MarketFeeReceiverUpdated(address newReceiver);
    event ListingDurationLimitsUpdated(uint256 minDuration, uint256 maxDuration);
    
    // ==================== 修饰符 ====================
    
    modifier onlyTokenOwner(uint256 tokenId) {
        require(nftContract.ownerOf(tokenId) == msg.sender, "NFTMarket: caller is not token owner");
        _;
    }
    
    modifier listingExists(uint256 tokenId) {
        require(_listings[tokenId].isActive, "NFTMarket: listing does not exist");
        _;
    }
    
    modifier listingNotExpired(uint256 tokenId) {
        require(_listings[tokenId].expiresAt > block.timestamp, "NFTMarket: listing expired");
        _;
    }
    
    modifier validDuration(uint256 duration) {
        require(duration >= minListingDuration, "NFTMarket: duration too short");
        require(duration <= maxListingDuration, "NFTMarket: duration too long");
        _;
    }
    
    // ==================== 构造函数 ====================
    
    constructor(
        address _nftContract,
        address _marketFeeReceiver
    ) Ownable(msg.sender) {
        require(_nftContract != address(0), "NFTMarket: invalid NFT contract");
        require(_marketFeeReceiver != address(0), "NFTMarket: invalid fee receiver");
        
        nftContract = IERC721(_nftContract);
        marketFeeReceiver = _marketFeeReceiver;
    }
    
    // ==================== 外部函数 ====================
    
    /**
     * @dev 上架NFT
     * @param tokenId 代币ID
     * @param price 价格（wei）
     * @param duration 上架时长（秒）
     */
    function listNFT(
        uint256 tokenId,
        uint256 price,
        uint256 duration
    ) external whenNotPaused validDuration(duration) nonReentrant {
        require(price > 0, "NFTMarket: price must be greater than 0");
        require(nftContract.ownerOf(tokenId) == msg.sender, "NFTMarket: caller is not token owner");
        require(!_listings[tokenId].isActive, "NFTMarket: token already listed");
        
        // 检查代币是否被授权给市场合约
        require(
            nftContract.isApprovedForAll(msg.sender, address(this)) ||
            nftContract.getApproved(tokenId) == address(this),
            "NFTMarket: market not approved for token"
        );
        
        // 创建列表
        _listings[tokenId] = NFTListing({
            tokenId: tokenId,
            seller: msg.sender,
            price: price,
            isActive: true,
            listedAt: block.timestamp,
            expiresAt: block.timestamp + duration
        });
        
        // 添加到活跃列表
        _addToActiveListings(tokenId);
        
        // 增加卖家上架计数
        _sellerListingCounts[msg.sender]++;
        
        emit NFTListed(tokenId, msg.sender, price, duration);
    }
    
    /**
     * @dev 购买NFT
     * @param tokenId 代币ID
     */
    function buyNFT(uint256 tokenId) external payable whenNotPaused listingExists(tokenId) listingNotExpired(tokenId) nonReentrant {
        NFTListing storage listing = _listings[tokenId];
        require(msg.value >= listing.price, "NFTMarket: insufficient payment");
        require(msg.sender != listing.seller, "NFTMarket: seller cannot buy own token");
        
        address seller = listing.seller;
        uint256 price = listing.price;
        
        // 清除列表
        _removeListing(tokenId);
        
        // 转移代币
        nftContract.safeTransferFrom(seller, msg.sender, tokenId);
        
        // 处理费用和付款
        _handlePayment(seller, price, msg.value);
        
        // 增加买家购买计数
        _buyerPurchaseCounts[msg.sender]++;
        
        emit NFTSold(tokenId, seller, msg.sender, price);
    }
    
    /**
     * @dev 取消上架
     * @param tokenId 代币ID
     */
    function cancelListing(uint256 tokenId) external whenNotPaused listingExists(tokenId) nonReentrant {
        NFTListing storage listing = _listings[tokenId];
        require(
            msg.sender == listing.seller || msg.sender == owner(),
            "NFTMarket: caller is not seller nor owner"
        );
        
        address seller = listing.seller;
        
        // 清除列表
        _removeListing(tokenId);
        
        // 减少卖家上架计数
        _sellerListingCounts[seller]--;
        
        emit ListingCancelled(tokenId, seller);
    }
    
    /**
     * @dev 更新NFT价格
     * @param tokenId 代币ID
     * @param newPrice 新价格
     */
    function updatePrice(uint256 tokenId, uint256 newPrice) external whenNotPaused listingExists(tokenId) {
        NFTListing storage listing = _listings[tokenId];
        require(msg.sender == listing.seller, "NFTMarket: caller is not seller");
        require(newPrice > 0, "NFTMarket: price must be greater than 0");
        
        listing.price = newPrice;
        
        emit ListingUpdated(tokenId, newPrice);
    }
    
    /**
     * @dev 批量上架NFT
     * @param tokenIds 代币ID数组
     * @param prices 价格数组
     * @param durations 时长数组
     */
    function batchListNFT(
        uint256[] calldata tokenIds,
        uint256[] calldata prices,
        uint256[] calldata durations
    ) external whenNotPaused nonReentrant {
        require(
            tokenIds.length == prices.length && tokenIds.length == durations.length,
            "NFTMarket: array lengths mismatch"
        );
        require(tokenIds.length > 0, "NFTMarket: empty arrays");
        
        for (uint256 i = 0; i < tokenIds.length; i++) {
            uint256 tokenId = tokenIds[i];
            uint256 price = prices[i];
            uint256 duration = durations[i];
            
            require(price > 0, "NFTMarket: price must be greater than 0");
            require(duration >= minListingDuration, "NFTMarket: duration too short");
            require(duration <= maxListingDuration, "NFTMarket: duration too long");
            require(nftContract.ownerOf(tokenId) == msg.sender, "NFTMarket: caller is not token owner");
            require(!_listings[tokenId].isActive, "NFTMarket: token already listed");
            
            // 检查代币是否被授权给市场合约
            require(
                nftContract.isApprovedForAll(msg.sender, address(this)) ||
                nftContract.getApproved(tokenId) == address(this),
                "NFTMarket: market not approved for token"
            );
            
            // 创建列表
            _listings[tokenId] = NFTListing({
                tokenId: tokenId,
                seller: msg.sender,
                price: price,
                isActive: true,
                listedAt: block.timestamp,
                expiresAt: block.timestamp + duration
            });
            
            // 添加到活跃列表
            _addToActiveListings(tokenId);
            
            emit NFTListed(tokenId, msg.sender, price, duration);
        }
        
        // 增加卖家上架计数
        _sellerListingCounts[msg.sender] += tokenIds.length;
    }
    
    /**
     * @dev 批量购买NFT
     * @param tokenIds 代币ID数组
     */
    function batchBuyNFT(uint256[] calldata tokenIds) external payable whenNotPaused nonReentrant {
        require(tokenIds.length > 0, "NFTMarket: empty token array");
        
        uint256 totalCost = 0;
        address[] memory sellers = new address[](tokenIds.length);
        uint256[] memory prices = new uint256[](tokenIds.length);
        
        // 计算总成本和验证列表
        for (uint256 i = 0; i < tokenIds.length; i++) {
            uint256 tokenId = tokenIds[i];
            require(_listings[tokenId].isActive, "NFTMarket: listing does not exist");
            require(_listings[tokenId].expiresAt > block.timestamp, "NFTMarket: listing expired");
            
            NFTListing storage listing = _listings[tokenId];
            require(msg.sender != listing.seller, "NFTMarket: seller cannot buy own token");
            
            totalCost += listing.price;
            sellers[i] = listing.seller;
            prices[i] = listing.price;
        }
        
        require(msg.value >= totalCost, "NFTMarket: insufficient payment");
        
        // 执行购买
        for (uint256 i = 0; i < tokenIds.length; i++) {
            uint256 tokenId = tokenIds[i];
            address seller = sellers[i];
            uint256 price = prices[i];
            
            // 清除列表
            _removeListing(tokenId);
            
            // 转移代币
            nftContract.safeTransferFrom(seller, msg.sender, tokenId);
            
            emit NFTSold(tokenId, seller, msg.sender, price);
        }
        
        // 处理费用和付款
        _handleBatchPayment(sellers, prices, msg.value);
        
        // 增加买家购买计数
        _buyerPurchaseCounts[msg.sender] += tokenIds.length;
    }
    
    // ==================== 查询函数 ====================
    
    /**
     * @dev 获取NFT列表信息
     * @param tokenId 代币ID
     * @return NFT列表信息
     */
    function getListing(uint256 tokenId) external view override returns (NFTListing memory) {
        return _listings[tokenId];
    }
    
    /**
     * @dev 获取所有活跃列表
     * @return 活跃列表数组
     */
    function getAllActiveListings() external view override returns (NFTListing[] memory) {
        uint256 activeCount = _activeListingIds.length;
        NFTListing[] memory activeListings = new NFTListing[](activeCount);
        
        for (uint256 i = 0; i < activeCount; i++) {
            uint256 tokenId = _activeListingIds[i];
            activeListings[i] = _listings[tokenId];
        }
        
        return activeListings;
    }
    
    /**
     * @dev 获取地址的上架代币数量
     * @param seller 卖家地址
     * @return 上架代币数量
     */
    function getSellerListingCount(address seller) external view returns (uint256) {
        return _sellerListingCounts[seller];
    }
    
    /**
     * @dev 获取地址的购买代币数量
     * @param buyer 买家地址
     * @return 购买代币数量
     */
    function getBuyerPurchaseCount(address buyer) external view returns (uint256) {
        return _buyerPurchaseCounts[buyer];
    }
    
    /**
     * @dev 获取活跃列表数量
     * @return 活跃列表数量
     */
    function getActiveListingCount() external view returns (uint256) {
        return _activeListingIds.length;
    }
    
    /**
     * @dev 检查代币是否已上架
     * @param tokenId 代币ID
     * @return 是否已上架
     */
    function isTokenListed(uint256 tokenId) external view returns (bool) {
        return _listings[tokenId].isActive;
    }
    
    /**
     * @dev 获取地址上架的所有代币
     * @param seller 卖家地址
     * @return 代币ID数组
     */
    function getSellerListings(address seller) external view returns (uint256[] memory) {
        uint256[] memory sellerTokens = new uint256[](_sellerListingCounts[seller]);
        uint256 count = 0;
        
        for (uint256 i = 0; i < _activeListingIds.length && count < sellerTokens.length; i++) {
            uint256 tokenId = _activeListingIds[i];
            if (_listings[tokenId].seller == seller) {
                sellerTokens[count] = tokenId;
                count++;
            }
        }
        
        return sellerTokens;
    }
    
    // ==================== 管理员函数 ====================
    
    /**
     * @dev 设置市场费用比例
     * @param newFeePercentage 新费用比例（基点）
     */
    function setMarketFeePercentage(uint256 newFeePercentage) external onlyOwner {
        require(newFeePercentage <= 1000, "NFTMarket: fee too high"); // 最大10%
        marketFeePercentage = newFeePercentage;
        emit MarketFeeUpdated(newFeePercentage);
    }
    
    /**
     * @dev 设置市场费用接收地址
     * @param newReceiver 新接收地址
     */
    function setMarketFeeReceiver(address newReceiver) external onlyOwner {
        require(newReceiver != address(0), "NFTMarket: invalid receiver address");
        marketFeeReceiver = newReceiver;
        emit MarketFeeReceiverUpdated(newReceiver);
    }
    
    /**
     * @dev 设置上架时长限制
     * @param minDuration 最小时长
     * @param maxDuration 最大时长
     */
    function setListingDurationLimits(uint256 minDuration, uint256 maxDuration) external onlyOwner {
        require(minDuration > 0, "NFTMarket: min duration must be greater than 0");
        require(maxDuration > minDuration, "NFTMarket: max duration must be greater than min duration");
        require(maxDuration <= 31536000, "NFTMarket: max duration too long"); // 最大1年
        
        minListingDuration = minDuration;
        maxListingDuration = maxDuration;
        
        emit ListingDurationLimitsUpdated(minDuration, maxDuration);
    }
    
    /**
     * @dev 暂停市场
     */
    function pause() external onlyOwner {
        _pause();
    }
    
    /**
     * @dev 恢复市场
     */
    function unpause() external onlyOwner {
        _unpause();
    }
    
    /**
     * @dev 紧急取消所有列表（仅限所有者）
     */
    function emergencyCancelAllListings() external onlyOwner {
        uint256[] memory activeIds = _activeListingIds;
        
        for (uint256 i = 0; i < activeIds.length; i++) {
            uint256 tokenId = activeIds[i];
            if (_listings[tokenId].isActive) {
                address seller = _listings[tokenId].seller;
                _removeListing(tokenId);
                _sellerListingCounts[seller]--;
                emit ListingCancelled(tokenId, seller);
            }
        }
    }
    
    /**
     * @dev 提取市场费用
     */
    function withdrawFees() external onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "NFTMarket: no fees to withdraw");
        
        (bool success, ) = payable(owner()).call{value: balance}("");
        require(success, "NFTMarket: fee withdrawal failed");
    }
    
    // ==================== 内部函数 ====================
    
    /**
     * @dev 添加到活跃列表
     * @param tokenId 代币ID
     */
    function _addToActiveListings(uint256 tokenId) internal {
        _activeListingIds.push(tokenId);
        _listingIndexes[tokenId] = _activeListingIds.length - 1;
    }
    
    /**
     * @dev 从活跃列表移除
     * @param tokenId 代币ID
     */
    function _removeListing(uint256 tokenId) internal {
        NFTListing storage listing = _listings[tokenId];
        require(listing.isActive, "NFTMarket: listing not active");
        
        // 从活跃列表中移除
        uint256 index = _listingIndexes[tokenId];
        uint256 lastIndex = _activeListingIds.length - 1;
        
        if (index != lastIndex) {
            uint256 lastTokenId = _activeListingIds[lastIndex];
            _activeListingIds[index] = lastTokenId;
            _listingIndexes[lastTokenId] = index;
        }
        
        _activeListingIds.pop();
        delete _listingIndexes[tokenId];
        
        // 清除列表信息
        delete _listings[tokenId];
    }
    
    /**
     * @dev 处理付款和费用
     * @param seller 卖家地址
     * @param price 价格
     * @param payment 支付金额
     */
    function _handlePayment(address seller, uint256 price, uint256 payment) internal {
        uint256 marketFee = (price * marketFeePercentage) / 10000;
        uint256 sellerAmount = price - marketFee;
        
        // 转移市场费用
        if (marketFee > 0) {
            (bool feeSuccess, ) = payable(marketFeeReceiver).call{value: marketFee}("");
            require(feeSuccess, "NFTMarket: fee transfer failed");
        }
        
        // 转移卖家金额
        (bool sellerSuccess, ) = payable(seller).call{value: sellerAmount}("");
        require(sellerSuccess, "NFTMarket: seller payment failed");
        
        // 退还多余金额
        uint256 refund = payment - price;
        if (refund > 0) {
            (bool refundSuccess, ) = payable(msg.sender).call{value: refund}("");
            require(refundSuccess, "NFTMarket: refund failed");
        }
    }
    
    /**
     * @dev 处理批量付款和费用
     * @param sellers 卖家地址数组
     * @param prices 价格数组
     * @param totalPayment 总支付金额
     */
    function _handleBatchPayment(address[] memory sellers, uint256[] memory prices, uint256 totalPayment) internal {
        uint256 totalCost = 0;
        uint256 totalMarketFee = 0;
        
        // 计算总成本和总费用
        for (uint256 i = 0; i < prices.length; i++) {
            totalCost += prices[i];
            totalMarketFee += (prices[i] * marketFeePercentage) / 10000;
        }
        
        // 转移市场费用
        if (totalMarketFee > 0) {
            (bool feeSuccess, ) = payable(marketFeeReceiver).call{value: totalMarketFee}("");
            require(feeSuccess, "NFTMarket: fee transfer failed");
        }
        
        // 转移卖家金额
        for (uint256 i = 0; i < sellers.length; i++) {
            uint256 sellerAmount = prices[i] - ((prices[i] * marketFeePercentage) / 10000);
            if (sellerAmount > 0) {
                (bool sellerSuccess, ) = payable(sellers[i]).call{value: sellerAmount}("");
                require(sellerSuccess, "NFTMarket: seller payment failed");
            }
        }
        
        // 退还多余金额
        uint256 refund = totalPayment - totalCost;
        if (refund > 0) {
            (bool refundSuccess, ) = payable(msg.sender).call{value: refund}("");
            require(refundSuccess, "NFTMarket: refund failed");
        }
    }
    
    // ==================== 接收函数 ====================
    
    /**
     * @dev 接收ETH
     */
    receive() external payable {}
}
