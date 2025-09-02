const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("ImageNFT", function () {
  let ImageNFT, NFTMarket;
  let imageNFT, nftMarket;
  let owner, user1, user2, user3;
  let ownerAddress, user1Address, user2Address, user3Address;

  // 测试元数据
  const testMetadata = {
    name: "Test NFT #1",
    description: "This is a test NFT for testing purposes",
    imageURI: "ipfs://QmNXoVSuVeNeVNViKwcmnsmAvyCfNUqPPohHh2vXHjwRLj",
    externalURI: "https://example.com/nft/1",
    attributes: '{"rarity": "common", "level": 1}',
    edition: 1,
    isRevealed: false
  };

  const testMetadata2 = {
    name: "Test NFT #2",
    description: "This is another test NFT",
    imageURI: "ipfs://QmNXoVSuVeNeVNViKwcmnsmAvyCfNUqPPohHh2vXHjwRLj",
    externalURI: "https://example.com/nft/2",
    attributes: '{"rarity": "rare", "level": 2}',
    edition: 2,
    isRevealed: false
  };

  beforeEach(async function () {
    // 获取签名者
    [owner, user1, user2, user3] = await ethers.getSigners();
    ownerAddress = await owner.getAddress();
    user1Address = await user1.getAddress();
    user2Address = await user2.getAddress();
    user3Address = await user3.getAddress();

    // 部署合约
    ImageNFT = await ethers.getContractFactory("ImageNFT");
    imageNFT = await ImageNFT.deploy(
      "Test NFT Collection",
      "TNFT",
      "https://ipfs.io/ipfs/",
      1000,
      ethers.parseEther("0.01"),
      ownerAddress
    );

    NFTMarket = await ethers.getContractFactory("NFTMarket");
    nftMarket = await NFTMarket.deploy(
      await imageNFT.getAddress(),
      ownerAddress
    );

    // 启用公开铸造
    await imageNFT.togglePublicMinting();
  });

  describe("部署", function () {
    it("应该正确部署合约", async function () {
      expect(await imageNFT.name()).to.equal("Test NFT Collection");
      expect(await imageNFT.symbol()).to.equal("TNFT");
      expect(await imageNFT.maxSupply()).to.equal(1000);
      expect(await imageNFT.mintPrice()).to.equal(ethers.parseEther("0.01"));
      expect(await imageNFT.owner()).to.equal(ownerAddress);
    });

    it("应该正确设置市场合约", async function () {
      expect(await nftMarket.nftContract()).to.equal(await imageNFT.getAddress());
      expect(await nftMarket.owner()).to.equal(ownerAddress);
    });
  });

  describe("铸造功能", function () {
    it("应该能够铸造单个NFT", async function () {
      const mintPrice = await imageNFT.mintPrice();
      
      await expect(
        imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice })
      ).to.emit(imageNFT, "NFTMinted");

      expect(await imageNFT.ownerOf(0)).to.equal(user1Address);
      expect(await imageNFT.getCurrentTokenId()).to.equal(1);
      
      const metadata = await imageNFT.getNFTMetadata(0);
      expect(metadata.name).to.equal(testMetadata.name);
      expect(metadata.imageURI).to.equal(testMetadata.imageURI);
      expect(metadata.creator).to.equal(user1Address);
    });

    it("应该能够批量铸造NFT", async function () {
      const mintPrice = await imageNFT.mintPrice();
      const totalPrice = mintPrice * 2n;
      
      await expect(
        imageNFT.connect(user1).batchMintNFT(
          user1Address,
          [testMetadata, testMetadata2],
          { value: totalPrice }
        )
      ).to.emit(imageNFT, "NFTMinted");

      expect(await imageNFT.ownerOf(0)).to.equal(user1Address);
      expect(await imageNFT.ownerOf(1)).to.equal(user1Address);
      expect(await imageNFT.getCurrentTokenId()).to.equal(2);
    });

    it("铸造时应该检查费用", async function () {
      const mintPrice = await imageNFT.mintPrice();
      const insufficientValue = mintPrice - ethers.parseEther("0.001");
      
      await expect(
        imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: insufficientValue })
      ).to.be.revertedWith("ImageNFT: insufficient mint fee");
    });

    it("铸造时应该检查图片URI", async function () {
      const mintPrice = await imageNFT.mintPrice();
      const invalidMetadata = { ...testMetadata, imageURI: "" };
      
      await expect(
        imageNFT.connect(user1).mintNFT(user1Address, invalidMetadata, { value: mintPrice })
      ).to.be.revertedWith("ImageNFT: image URI required");
    });
  });

  describe("元数据管理", function () {
    let tokenId;

    beforeEach(async function () {
      const mintPrice = await imageNFT.mintPrice();
      await imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice });
      tokenId = 0;
    });

    it("应该能够获取NFT元数据", async function () {
      const metadata = await imageNFT.getNFTMetadata(tokenId);
      expect(metadata.name).to.equal(testMetadata.name);
      expect(metadata.description).to.equal(testMetadata.description);
      expect(metadata.imageURI).to.equal(testMetadata.imageURI);
      expect(metadata.creator).to.equal(user1Address);
    });

    it("应该能够更新NFT元数据", async function () {
      const newMetadata = { ...testMetadata, name: "Updated NFT Name" };
      
      await expect(
        imageNFT.connect(user1).updateMetadata(tokenId, newMetadata)
      ).to.emit(imageNFT, "NFTMetadataUpdated");

      const updatedMetadata = await imageNFT.getNFTMetadata(tokenId);
      expect(updatedMetadata.name).to.equal("Updated NFT Name");
    });

    it("应该能够揭示NFT", async function () {
      await expect(
        imageNFT.connect(user1).revealNFT(tokenId)
      ).to.emit(imageNFT, "NFTRevealed");

      const metadata = await imageNFT.getNFTMetadata(tokenId);
      expect(metadata.isRevealed).to.be.true;
    });

    it("只有代币所有者才能更新元数据", async function () {
      const newMetadata = { ...testMetadata, name: "Updated NFT Name" };
      
      await expect(
        imageNFT.connect(user2).updateMetadata(tokenId, newMetadata)
      ).to.be.revertedWith("ImageNFT: caller is not token owner");
    });
  });

  describe("代币管理", function () {
    let tokenId;

    beforeEach(async function () {
      const mintPrice = await imageNFT.mintPrice();
      await imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice });
      tokenId = 0;
    });

    it("应该能够转移NFT", async function () {
      await imageNFT.connect(user1).transferFrom(user1Address, user2Address, tokenId);
      expect(await imageNFT.ownerOf(tokenId)).to.equal(user2Address);
    });

    it("应该能够授权操作者", async function () {
      await imageNFT.connect(user1).setApprovalForAll(user2Address, true);
      expect(await imageNFT.isApprovedForAll(user1Address, user2Address)).to.be.true;
    });

    it("应该能够销毁NFT", async function () {
      await expect(
        imageNFT.connect(user1).burnNFT(tokenId)
      ).to.emit(imageNFT, "NFTBurned");

      await expect(
        imageNFT.ownerOf(tokenId)
      ).to.be.revertedWith("ERC721: invalid token ID");
    });

    it("应该能够冻结和解冻NFT", async function () {
      await expect(
        imageNFT.connect(user1).freezeNFT(tokenId)
      ).to.emit(imageNFT, "NFTFrozen");

      expect(await imageNFT.isTokenFrozen(tokenId)).to.be.true;

      await expect(
        imageNFT.connect(user1).unfreezeNFT(tokenId)
      ).to.emit(imageNFT, "NFTUnfrozen");

      expect(await imageNFT.isTokenFrozen(tokenId)).to.be.false;
    });
  });

  describe("查询功能", function () {
    beforeEach(async function () {
      const mintPrice = await imageNFT.mintPrice();
      await imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice });
      await imageNFT.connect(user1).mintNFT(user1Address, testMetadata2, { value: mintPrice });
    });

    it("应该能够获取代币创建者", async function () {
      expect(await imageNFT.getTokenCreator(0)).to.equal(user1Address);
      expect(await imageNFT.getTokenCreator(1)).to.equal(user1Address);
    });

    it("应该能够获取创建者代币数量", async function () {
      expect(await imageNFT.getCreatorTokenCount(user1Address)).to.equal(2);
    });

    it("应该能够获取剩余供应量", async function () {
      expect(await imageNFT.getRemainingSupply()).to.equal(998);
    });

    it("应该能够获取代币图片URI", async function () {
      expect(await imageNFT.getImageURI(0)).to.equal(testMetadata.imageURI);
      expect(await imageNFT.getImageURI(1)).to.equal(testMetadata2.imageURI);
    });
  });

  describe("管理员功能", function () {
    it("应该能够设置铸造价格", async function () {
      const newPrice = ethers.parseEther("0.02");
      
      await expect(
        imageNFT.setMintPrice(newPrice)
      ).to.emit(imageNFT, "MintPriceUpdated");

      expect(await imageNFT.mintPrice()).to.equal(newPrice);
    });

    it("应该能够设置最大供应量", async function () {
      const newMaxSupply = 2000;
      
      await expect(
        imageNFT.setMaxSupply(newMaxSupply)
      ).to.emit(imageNFT, "MaxSupplyUpdated");

      expect(await imageNFT.maxSupply()).to.equal(newMaxSupply);
    });

    it("应该能够管理白名单", async function () {
      await imageNFT.addToWhitelist(user1Address);
      expect(await imageNFT.isWhitelisted(user1Address)).to.be.true;

      await imageNFT.removeFromWhitelist(user1Address);
      expect(await imageNFT.isWhitelisted(user1Address)).to.be.false;
    });

    it("应该能够暂停和恢复合约", async function () {
      await imageNFT.pause();
      expect(await imageNFT.paused()).to.be.true;

      await imageNFT.unpause();
      expect(await imageNFT.paused()).to.be.false;
    });

    it("非所有者不能调用管理员函数", async function () {
      await expect(
        imageNFT.connect(user1).setMintPrice(ethers.parseEther("0.02"))
      ).to.be.revertedWith("Ownable: caller is not the owner");
    });
  });

  describe("市场集成", function () {
    let tokenId;

    beforeEach(async function () {
      const mintPrice = await imageNFT.mintPrice();
      await imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice });
      tokenId = 0;
      
      // 授权市场合约
      await imageNFT.connect(user1).setApprovalForAll(await nftMarket.getAddress(), true);
    });

    it("应该能够上架NFT到市场", async function () {
      const price = ethers.parseEther("0.1");
      const duration = 3600; // 1小时
      
      await expect(
        nftMarket.connect(user1).listNFT(tokenId, price, duration)
      ).to.emit(nftMarket, "NFTListed");

      const listing = await nftMarket.getListing(tokenId);
      expect(listing.isActive).to.be.true;
      expect(listing.price).to.equal(price);
      expect(listing.seller).to.equal(user1Address);
    });

    it("应该能够购买NFT", async function () {
      const price = ethers.parseEther("0.1");
      const duration = 3600;
      
      await nftMarket.connect(user1).listNFT(tokenId, price, duration);
      
      await expect(
        nftMarket.connect(user2).buyNFT(tokenId, { value: price })
      ).to.emit(nftMarket, "NFTSold");

      expect(await imageNFT.ownerOf(tokenId)).to.equal(user2Address);
    });

    it("应该能够取消上架", async function () {
      const price = ethers.parseEther("0.1");
      const duration = 3600;
      
      await nftMarket.connect(user1).listNFT(tokenId, price, duration);
      
      await expect(
        nftMarket.connect(user1).cancelListing(tokenId)
      ).to.emit(nftMarket, "ListingCancelled");

      const listing = await nftMarket.getListing(tokenId);
      expect(listing.isActive).to.be.false;
    });
  });

  describe("边界情况", function () {
    it("应该检查最大供应量限制", async function () {
      const mintPrice = await imageNFT.mintPrice();
      const maxSupply = await imageNFT.maxSupply();
      
      // 铸造到最大供应量
      for (let i = 0; i < maxSupply; i++) {
        await imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice });
      }
      
      // 尝试超额铸造
      await expect(
        imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice })
      ).to.be.revertedWith("ImageNFT: max supply reached");
    });

    it("应该检查代币存在性", async function () {
      await expect(
        imageNFT.getNFTMetadata(999)
      ).to.be.revertedWith("ImageNFT: token does not exist");
    });

    it("应该检查代币冻结状态", async function () {
      const mintPrice = await imageNFT.mintPrice();
      await imageNFT.connect(user1).mintNFT(user1Address, testMetadata, { value: mintPrice });
      
      await imageNFT.connect(user1).freezeNFT(0);
      
      await expect(
        imageNFT.connect(user1).transferFrom(user1Address, user2Address, 0)
      ).to.be.revertedWith("ImageNFT: token is frozen");
    });
  });
});
