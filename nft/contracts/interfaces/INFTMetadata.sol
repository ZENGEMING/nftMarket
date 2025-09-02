// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title INFTMetadata
 * @dev NFT元数据接口，定义NFT的基本属性
 */
interface INFTMetadata {
    /**
     * @dev NFT元数据结构
     */
    struct NFTData {
        string name;           // NFT名称
        string description;    // NFT描述
        string imageURI;       // 图片IPFS URI
        string externalURI;    // 外部链接URI
        string attributes;     // 属性JSON字符串
        uint256 createdAt;     // 创建时间
        address creator;       // 创建者地址
        uint256 edition;       // 版本号
        bool isRevealed;       // 是否已揭示
    }
    
    /**
     * @dev 获取NFT元数据
     * @param tokenId 代币ID
     * @return NFT元数据
     */
    function getNFTMetadata(uint256 tokenId) external view returns (NFTData memory);
    
    /**
     * @dev 设置NFT元数据
     * @param tokenId 代币ID
     * @param metadata 元数据
     */
    function setNFTMetadata(uint256 tokenId, NFTData calldata metadata) external;
    
    /**
     * @dev 获取NFT图片URI
     * @param tokenId 代币ID
     * @return 图片URI
     */
    function getImageURI(uint256 tokenId) external view returns (string memory);
    
    /**
     * @dev 揭示NFT（显示真实元数据）
     * @param tokenId 代币ID
     */
    function revealNFT(uint256 tokenId) external;
}
