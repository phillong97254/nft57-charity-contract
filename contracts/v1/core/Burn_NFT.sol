// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract NFTProjectManager is ERC721, Ownable {
    // Mapping lưu trữ NFT liên kết với dự án
    mapping(uint256 => uint256) public projectOfToken;
    // Mapping lưu trữ danh sách tokenId của từng dự án
    mapping(uint256 => uint256[]) public tokensInProject;
    // Đếm số lượng NFT
    uint256 private _tokenIdCounter;

    // Sự kiện khi NFT được thêm vào dự án
    event NFTAddedToProject(uint256 indexed tokenId, uint256 indexed projectId);
    // Sự kiện khi NFT bị xóa khỏi dự án
    event NFTRemovedFromProject(uint256 indexed tokenId, uint256 indexed projectId);
    // Sự kiện khi NFT bị burn
    event NFTBurned(uint256 indexed tokenId, uint256 indexed projectId);

    constructor(string memory name, string memory symbol) 
        ERC721(name, symbol) 
        Ownable(msg.sender) 
    {
        _tokenIdCounter = 0;
    }

    // Mint NFT và liên kết với dự án
    function mintNFT(address to, uint256 projectId) external onlyOwner {
        require(to != address(0), "Invalid recipient address");
        
        _tokenIdCounter++;
        uint256 newTokenId = _tokenIdCounter;
        _mint(to, newTokenId);
        projectOfToken[newTokenId] = projectId;
        tokensInProject[projectId].push(newTokenId);

        emit NFTAddedToProject(newTokenId, projectId);
    }

    // Burn NFT và xóa khỏi dự án
    function burnNFT(uint256 tokenId) external onlyOwner {
        require(_exists(tokenId), "NFT does not exist");
        
        uint256 projectId = projectOfToken[tokenId];
        _burn(tokenId);
        
        // Xóa tokenId khỏi danh sách dự án
        _removeTokenFromProject(tokenId, projectId);
        
        emit NFTBurned(tokenId, projectId);
        emit NFTRemovedFromProject(tokenId, projectId);
    }

    // Xóa NFT khỏi dự án mà không burn
    function removeNFTFromProject(uint256 tokenId) external onlyOwner {
        require(_exists(tokenId), "NFT does not exist");
        
        uint256 projectId = projectOfToken[tokenId];
        _removeTokenFromProject(tokenId, projectId);
        
        emit NFTRemovedFromProject(tokenId, projectId);
    }

    // Hàm nội bộ để xóa tokenId khỏi danh sách dự án
    function _removeTokenFromProject(uint256 tokenId, uint256 projectId) private {
        uint256[] storage tokens = tokensInProject[projectId];
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokens[i] == tokenId) {
                // Di chuyển phần tử cuối lên vị trí bị xóa
                tokens[i] = tokens[tokens.length - 1];
                tokens.pop();
                break;
            }
        }
        // Xóa liên kết dự án của token
        delete projectOfToken[tokenId];
    }

    // Override _burn từ ERC721
    function _burn(uint256 tokenId) internal override {
        super._burn(tokenId);
    }

    // Lấy danh sách NFT trong dự án
    function getTokensInProject(uint256 projectId) external view returns (uint256[] memory) {
        return tokensInProject[projectId];
    }

    // Kiểm tra dự án của NFT
    function getProjectOfToken(uint256 tokenId) external view returns (uint256) {
        require(_exists(tokenId), "NFT does not exist");
        return projectOfToken[tokenId];
    }
}