// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface ITraitDrawer {
    /// @notice True once the rarity table can no longer change.
    function locked() external view returns (bool);

    /// @notice True once the random seed has arrived.
    function revealed() external view returns (bool);

    /// @notice Ask Chainlink VRF for the collection seed. Only the NFT contract may call this.
    function requestSeed() external returns (uint256 requestId);

    /// @notice Option index drawn for `tokenId` in every category, in category order.
    function draw(uint256 tokenId) external view returns (uint8[] memory options);

    /// @notice Same as `draw`, with category and option names.
    function drawNames(uint256 tokenId) external view returns (string[] memory categories, string[] memory options);
}
