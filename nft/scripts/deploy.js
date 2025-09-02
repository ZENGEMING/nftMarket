const { ethers } = require("hardhat");

async function main() {
  console.log("开始部署NFT合约...");

  // 获取部署账户
  const [deployer] = await ethers.getSigners();
  console.log("部署账户:", deployer.address);
  console.log("账户余额:", ethers.formatEther(await ethers.provider.getBalance(deployer.address)), "ETH");

  // 部署参数
  const nftName = "My Image NFT Collection";
  const nftSymbol = "MINFT";
  const baseTokenURI = "https://ipfs.io/ipfs/"; // 基础IPFS URI
  const maxSupply = 10000; // 最大供应量
  const mintPrice = ethers.parseEther("0.01"); // 铸造价格 0.01 ETH
  const platformFeeReceiver = deployer.address; // 平台费用接收地址

  // 部署ImageNFT合约
  console.log("\n部署ImageNFT合约...");
  const ImageNFT = await ethers.getContractFactory("ImageNFT");
  const imageNFT = await ImageNFT.deploy(
    nftName,
    nftSymbol,
    baseTokenURI,
    maxSupply,
    mintPrice,
    platformFeeReceiver
  );
  await imageNFT.waitForDeployment();
  const imageNFTAddress = await imageNFT.getAddress();
  console.log("ImageNFT合约已部署到:", imageNFTAddress);

  // 部署NFTMarket合约
  console.log("\n部署NFTMarket合约...");
  const NFTMarket = await ethers.getContractFactory("NFTMarket");
  const nftMarket = await NFTMarket.deploy(
    imageNFTAddress,
    platformFeeReceiver
  );
  await nftMarket.waitForDeployment();
  const nftMarketAddress = await nftMarket.getAddress();
  console.log("NFTMarket合约已部署到:", nftMarketAddress);

  // 验证合约
  console.log("\n验证合约...");
  
  // 验证ImageNFT合约
  const nftNameResult = await imageNFT.name();
  const nftSymbolResult = await imageNFT.symbol();
  const nftMaxSupply = await imageNFT.maxSupply();
  const nftMintPrice = await imageNFT.mintPrice();
  
  console.log("ImageNFT合约验证:");
  console.log("- 名称:", nftNameResult);
  console.log("- 符号:", nftSymbolResult);
  console.log("- 最大供应量:", nftMaxSupply.toString());
  console.log("- 铸造价格:", ethers.formatEther(nftMintPrice), "ETH");

  // 验证NFTMarket合约
  const marketNFTContract = await nftMarket.nftContract();
  const marketFeePercentage = await nftMarket.marketFeePercentage();
  
  console.log("\nNFTMarket合约验证:");
  console.log("- NFT合约地址:", marketNFTContract);
  console.log("- 市场费用比例:", marketFeePercentage.toString(), "基点 (2.5%)");

  // 设置市场合约为NFT合约的授权操作者（可选）
  console.log("\n设置市场合约授权...");
  const setApprovalTx = await imageNFT.setApprovalForAll(nftMarketAddress, true);
  await setApprovalTx.wait();
  console.log("市场合约已获得NFT合约的授权");

  // 启用公开铸造（可选）
  console.log("\n启用公开铸造...");
  const toggleMintingTx = await imageNFT.togglePublicMinting();
  await toggleMintingTx.wait();
  console.log("公开铸造已启用");

  // 部署完成
  console.log("\n=== 部署完成 ===");
  console.log("ImageNFT合约地址:", imageNFTAddress);
  console.log("NFTMarket合约地址:", nftMarketAddress);
  console.log("部署账户:", deployer.address);
  
  // 保存部署信息到文件
  const deploymentInfo = {
    network: "hardhat",
    deployer: deployer.address,
    contracts: {
      ImageNFT: {
        address: imageNFTAddress,
        name: nftName,
        symbol: nftSymbol,
        baseTokenURI: baseTokenURI,
        maxSupply: maxSupply.toString(),
        mintPrice: mintPrice.toString(),
        platformFeeReceiver: platformFeeReceiver
      },
      NFTMarket: {
        address: nftMarketAddress,
        nftContract: imageNFTAddress,
        marketFeePercentage: "250",
        marketFeeReceiver: platformFeeReceiver
      }
    },
    deploymentTime: new Date().toISOString()
  };

  const fs = require("fs");
  fs.writeFileSync(
    "deployment-info.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log("\n部署信息已保存到 deployment-info.json");

  // 使用说明
  console.log("\n=== 使用说明 ===");
  console.log("1. 铸造NFT:");
  console.log(`   await imageNFT.mintNFT(to, metadata, { value: ${ethers.formatEther(mintPrice)} })`);
  console.log("\n2. 上架NFT到市场:");
  console.log("   await imageNFT.approve(nftMarketAddress, tokenId)");
  console.log("   await nftMarket.listNFT(tokenId, price, duration)");
  console.log("\n3. 购买NFT:");
  console.log("   await nftMarket.buyNFT(tokenId, { value: price })");
  console.log("\n4. 查看NFT信息:");
  console.log("   await imageNFT.getNFTMetadata(tokenId)");
  console.log("   await imageNFT.getImageURI(tokenId)");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("部署失败:", error);
    process.exit(1);
  });
