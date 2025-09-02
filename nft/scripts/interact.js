const { ethers } = require("hardhat");

async function main() {
  console.log("=== NFT合约交互示例 ===\n");

  // 获取签名者
  const [owner, user1, user2, user3] = await ethers.getSigners();
  console.log("账户信息:");
  console.log("- 所有者:", await owner.getAddress());
  console.log("- 用户1:", await user1.getAddress());
  console.log("- 用户2:", await user2.getAddress());
  console.log("- 用户3:", await user3.getAddress());

  // 部署合约
  console.log("\n部署合约...");
  const ImageNFT = await ethers.getContractFactory("ImageNFT");
  const imageNFT = await ImageNFT.deploy(
    "My Awesome NFT Collection",
    "MANFT",
    "https://ipfs.io/ipfs/",
    1000,
    ethers.parseEther("0.01"),
    await owner.getAddress()
  );
  await imageNFT.waitForDeployment();
  console.log("ImageNFT合约已部署到:", await imageNFT.getAddress());

  const NFTMarket = await ethers.getContractFactory("NFTMarket");
  const nftMarket = await NFTMarket.deploy(
    await imageNFT.getAddress(),
    await owner.getAddress()
  );
  await nftMarket.waitForDeployment();
  console.log("NFTMarket合约已部署到:", await nftMarket.getAddress());

  // 启用公开铸造
  await imageNFT.togglePublicMinting();
  console.log("公开铸造已启用");

  // 示例1: 铸造NFT
  console.log("\n=== 示例1: 铸造NFT ===");
  
  const nftMetadata = {
    name: "My First NFT",
    description: "This is my first NFT created on the blockchain",
    imageURI: "ipfs://QmNXoVSuVeNeVNViKwcmnsmAvyCfNUqPPohHh2vXHjwRLj",
    externalURI: "https://example.com/nft/1",
    attributes: '{"rarity": "legendary", "power": 100, "element": "fire"}',
    edition: 1,
    isRevealed: false
  };

  const mintPrice = await imageNFT.mintPrice();
  console.log("铸造价格:", ethers.formatEther(mintPrice), "ETH");

  const mintTx = await imageNFT.connect(user1).mintNFT(
    await user1.getAddress(),
    nftMetadata,
    { value: mintPrice }
  );
  await mintTx.wait();
  console.log("NFT已铸造，代币ID: 0");

  // 查看NFT信息
  const tokenMetadata = await imageNFT.getNFTMetadata(0);
  console.log("NFT元数据:");
  console.log("- 名称:", tokenMetadata.name);
  console.log("- 描述:", tokenMetadata.description);
  console.log("- 图片URI:", tokenMetadata.imageURI);
  console.log("- 创建者:", tokenMetadata.creator);
  console.log("- 创建时间:", new Date(Number(tokenMetadata.createdAt) * 1000).toLocaleString());

  // 示例2: 批量铸造NFT
  console.log("\n=== 示例2: 批量铸造NFT ===");
  
  const batchMetadata = [
    {
      name: "NFT #2",
      description: "Second NFT in the collection",
      imageURI: "ipfs://QmNXoVSuVeNeVNViKwcmnsmAvyCfNUqPPohHh2vXHjwRLj",
      externalURI: "https://example.com/nft/2",
      attributes: '{"rarity": "epic", "power": 85, "element": "water"}',
      edition: 2,
      isRevealed: false
    },
    {
      name: "NFT #3",
      description: "Third NFT in the collection",
      imageURI: "ipfs://QmNXoVSuVeNeVNViKwcmnsmAvyCfNUqPPohHh2vXHjwRLj",
      externalURI: "https://example.com/nft/3",
      attributes: '{"rarity": "rare", "power": 70, "element": "earth"}',
      edition: 3,
      isRevealed: false
    }
  ];

  const batchMintTx = await imageNFT.connect(user1).batchMintNFT(
    await user1.getAddress(),
    batchMetadata,
    { value: mintPrice * 2n }
  );
  await batchMintTx.wait();
  console.log("批量铸造完成，代币ID: 1, 2");

  // 查看用户拥有的NFT
  const user1Balance = await imageNFT.balanceOf(await user1.getAddress());
  console.log("用户1拥有的NFT数量:", user1Balance.toString());

  // 示例3: 转移NFT
  console.log("\n=== 示例3: 转移NFT ===");
  
  const transferTx = await imageNFT.connect(user1).transferFrom(
    await user1.getAddress(),
    await user2.getAddress(),
    1
  );
  await transferTx.wait();
  console.log("NFT #1 已转移给用户2");

  const newOwner = await imageNFT.ownerOf(1);
  console.log("NFT #1 的新所有者:", newOwner);

  // 示例4: 授权操作
  console.log("\n=== 示例4: 授权操作 ===");
  
  await imageNFT.connect(user1).setApprovalForAll(await user3.getAddress(), true);
  console.log("用户1已授权用户3操作其所有NFT");

  const isApproved = await imageNFT.isApprovedForAll(await user1.getAddress(), await user3.getAddress());
  console.log("授权状态:", isApproved);

  // 示例5: 上架NFT到市场
  console.log("\n=== 示例5: 上架NFT到市场 ===");
  
  // 授权市场合约
  await imageNFT.connect(user1).setApprovalForAll(await nftMarket.getAddress(), true);
  console.log("用户1已授权市场合约");

  const listingPrice = ethers.parseEther("0.1");
  const listingDuration = 3600; // 1小时
  
  const listTx = await nftMarket.connect(user1).listNFT(0, listingPrice, listingDuration);
  await listTx.wait();
  console.log("NFT #0 已上架到市场，价格:", ethers.formatEther(listingPrice), "ETH");

  const listing = await nftMarket.getListing(0);
  console.log("上架信息:");
  console.log("- 价格:", ethers.formatEther(listing.price), "ETH");
  console.log("- 卖家:", listing.seller);
  console.log("- 上架时间:", new Date(Number(listing.listedAt) * 1000).toLocaleString());
  console.log("- 过期时间:", new Date(Number(listing.expiresAt) * 1000).toLocaleString());

  // 示例6: 购买NFT
  console.log("\n=== 示例6: 购买NFT ===");
  
  const buyTx = await nftMarket.connect(user3).buyNFT(0, { value: listingPrice });
  await buyTx.wait();
  console.log("用户3已购买NFT #0");

  const finalOwner = await imageNFT.ownerOf(0);
  console.log("NFT #0 的最终所有者:", finalOwner);

  // 查看市场状态
  const activeListings = await nftMarket.getAllActiveListings();
  console.log("当前活跃上架数量:", activeListings.length);

  // 示例7: 更新NFT元数据
  console.log("\n=== 示例7: 更新NFT元数据 ===");
  
  const updatedMetadata = { ...nftMetadata, name: "Updated NFT Name" };
  
  const updateTx = await imageNFT.connect(user3).updateMetadata(0, updatedMetadata);
  await updateTx.wait();
  console.log("NFT #0 元数据已更新");

  const updatedTokenMetadata = await imageNFT.getNFTMetadata(0);
  console.log("更新后的名称:", updatedTokenMetadata.name);

  // 示例8: 揭示NFT
  console.log("\n=== 示例8: 揭示NFT ===");
  
  const revealTx = await imageNFT.connect(user3).revealNFT(0);
  await revealTx.wait();
  console.log("NFT #0 已揭示");

  const revealedMetadata = await imageNFT.getNFTMetadata(0);
  console.log("揭示状态:", revealedMetadata.isRevealed);

  // 示例9: 冻结和解冻NFT
  console.log("\n=== 示例9: 冻结和解冻NFT ===");
  
  const freezeTx = await imageNFT.connect(user3).freezeNFT(0);
  await freezeTx.wait();
  console.log("NFT #0 已冻结");

  const isFrozen = await imageNFT.isTokenFrozen(0);
  console.log("冻结状态:", isFrozen);

  const unfreezeTx = await imageNFT.connect(user3).unfreezeNFT(0);
  await unfreezeTx.wait();
  console.log("NFT #0 已解冻");

  // 示例10: 查看统计信息
  console.log("\n=== 示例10: 查看统计信息 ===");
  
  const totalSupply = await imageNFT.getCurrentTokenId();
  const remainingSupply = await imageNFT.getRemainingSupply();
  const maxSupply = await imageNFT.maxSupply();
  
  console.log("NFT统计信息:");
  console.log("- 当前供应量:", totalSupply.toString());
  console.log("- 剩余可铸造:", remainingSupply.toString());
  console.log("- 最大供应量:", maxSupply.toString());

  const creatorCount = await imageNFT.getCreatorTokenCount(await user1.getAddress());
  console.log("- 用户1创建的NFT数量:", creatorCount.toString());

  // 示例11: 管理员功能
  console.log("\n=== 示例11: 管理员功能 ===");
  
  const newMintPrice = ethers.parseEther("0.02");
  await imageNFT.setMintPrice(newMintPrice);
  console.log("铸造价格已更新为:", ethers.formatEther(newMintPrice), "ETH");

  await imageNFT.addToWhitelist(await user2.getAddress());
  console.log("用户2已添加到白名单");

  const isWhitelisted = await imageNFT.isWhitelisted(await user2.getAddress());
  console.log("用户2白名单状态:", isWhitelisted);

  // 示例12: 销毁NFT
  console.log("\n=== 示例12: 销毁NFT ===");
  
  const burnTx = await imageNFT.connect(user3).burnNFT(0);
  await burnTx.wait();
  console.log("NFT #0 已销毁");

  await expect(imageNFT.ownerOf(0)).to.be.revertedWith("ERC721: invalid token ID");
  console.log("NFT #0 已不存在");

  console.log("\n=== 交互示例完成 ===");
  console.log("合约地址:");
  console.log("- ImageNFT:", await imageNFT.getAddress());
  console.log("- NFTMarket:", await nftMarket.getAddress());
}

// 运行交互示例
main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("交互失败:", error);
    process.exit(1);
  });
