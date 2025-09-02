// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title INFTMarket
 * @dev NFT市场接口，定义NFT的买卖功能
 */
interface INFTMarket {
    /**
     * @dev NFT列表结构
     */
    struct NFTListing {
        uint256 tokenId;       // 代币ID
        address seller;        // 卖家地址
        uint256 price;         // 价格（wei）
        bool isActive;         // 是否活跃
        uint256 listedAt;      // 上架时间
        uint256 expiresAt;     // 过期时间
    }
    
    /**
     * @dev 上架NFT
     * @param tokenId 代币ID
     * @param price 价格（wei）
     * @param duration 上架时长（秒）
     */
    function listNFT(uint256 tokenId, uint256 price, uint256 duration) external;
    
    /**
     * @dev 购买NFT
     * @param tokenId 代币ID
     */
    function buyNFT(uint256 tokenId) external payable;
    
    /**
     * @dev 取消上架
     * @param tokenId 代币ID
     */
    function cancelListing(uint256 tokenId) external;
    
    /**
     * @dev 获取NFT列表信息
     * @param tokenId 代币ID
     * @return NFT列表信息
     */
    function getListing(uint256 tokenId) external view returns (NFTListing memory);
    
    /**
     * @dev 获取所有活跃列表
     * @return 活跃列表数组
     */
    function getAllActiveListings() external view returns (NFTListing[] memory);
    
    /**
     * @dev 更新NFT价格
     * @param tokenId 代币ID
     * @param newPrice 新价格
     */
    function updatePrice(uint256 tokenId, uint256 newPrice) external;
}
