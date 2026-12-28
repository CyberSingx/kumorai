// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ERC721A} from "erc721a/contracts/ERC721A.sol";
import {ERC2981} from "@openzeppelin/contracts/token/common/ERC2981.sol";
import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {MerkleProof} from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {ITraitDrawer} from "./interfaces/ITraitDrawer.sol";

/// @title Kumorai
/// @notice Blind box collection: allowlist sale, public sale, then one reveal for everyone.
///
/// Closed <-> Allowlist <-> Public -> Ended -> seed requested -> revealed -> images published -> frozen
///
/// Ending the sale is irreversible and fixes the supply before the random seed is requested, so
/// nobody can choose which token to buy knowing its traits.
contract Kumorai is ERC721A, ERC2981, Ownable2Step {
    enum Phase {
        Closed,
        Allowlist,
        Public,
        Ended
    }

    struct SaleConfig {
        uint256 maxSupply;
        uint256 maxPerWallet;
        uint256 allowlistPrice;
        uint256 publicPrice;
    }

    /// @dev ERC-4906, metadata update events.
    bytes4 private constant ERC4906_INTERFACE_ID = 0x49064906;

    ITraitDrawer public immutable drawer;
    uint256 public immutable maxSupply;
    /// @notice Limit per wallet, counted over both sale phases.
    uint256 public immutable maxPerWallet;
    uint256 public immutable allowlistPrice;
    uint256 public immutable publicPrice;

    Phase public phase;
    bool public metadataFrozen;
    bytes32 public allowlistRoot;
    /// @notice Metadata shown for every token until the final metadata is published.
    string public boxURI;

    string private _revealedBaseURI;

    event PhaseChanged(Phase phase);
    event AllowlistRootSet(bytes32 root);
    event RevealRequested(uint256 indexed requestId);
    event MetadataFrozen(string baseURI);
    event Withdrawn(address indexed to, uint256 amount);
    event BatchMetadataUpdate(uint256 _fromTokenId, uint256 _toTokenId);

    error ZeroAddress();
    error InvalidSaleConfig();
    error WrongPhase();
    error SaleHasEnded();
    error TraitTableNotLocked();
    error NotAllowlisted();
    error WrongPayment(uint256 expected);
    error WalletLimitExceeded();
    error SoldOut();
    error NothingMinted();
    error NotRevealed();
    error MetadataIsFrozen();
    error EmptyBaseURI();

    constructor(
        string memory name_,
        string memory symbol_,
        address initialOwner,
        address drawer_,
        SaleConfig memory sale,
        address royaltyReceiver,
        uint96 royaltyBps,
        string memory boxURI_
    ) ERC721A(name_, symbol_) Ownable(initialOwner) {
        if (drawer_ == address(0)) revert ZeroAddress();
        if (sale.maxSupply == 0 || sale.maxPerWallet == 0) revert InvalidSaleConfig();

        drawer = ITraitDrawer(drawer_);
        maxSupply = sale.maxSupply;
        maxPerWallet = sale.maxPerWallet;
        allowlistPrice = sale.allowlistPrice;
        publicPrice = sale.publicPrice;
        boxURI = boxURI_;
        _setDefaultRoyalty(royaltyReceiver, royaltyBps);
    }

    // ------------------------------------------------------------------- sale

    function allowlistMint(uint256 quantity, bytes32[] calldata proof) external payable {
        if (phase != Phase.Allowlist) revert WrongPhase();
        // Double hashing matches OpenZeppelin's merkle-tree library and prevents second preimages.
        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(msg.sender))));
        if (!MerkleProof.verifyCalldata(proof, allowlistRoot, leaf)) revert NotAllowlisted();
        _buy(quantity, allowlistPrice);
    }

    function publicMint(uint256 quantity) external payable {
        if (phase != Phase.Public) revert WrongPhase();
        _buy(quantity, publicPrice);
    }

    function numberMinted(address account) external view returns (uint256) {
        return _numberMinted(account);
    }

    function _buy(uint256 quantity, uint256 price) private {
        // The supply check comes first and bounds `quantity`, so nothing below can overflow.
        if (quantity > maxSupply - _totalMinted()) revert SoldOut();
        if (_numberMinted(msg.sender) + quantity > maxPerWallet) revert WalletLimitExceeded();
        if (msg.value != price * quantity) revert WrongPayment(price * quantity);
        // `_mint`, not `_safeMint`: no callback into the buyer, hence no reentrancy.
        _mint(msg.sender, quantity);
    }

    // ------------------------------------------------------------------ admin

    /// @notice Open, switch or pause the sale. Use `endSale` to end it.
    function setPhase(Phase newPhase) external onlyOwner {
        if (phase == Phase.Ended) revert SaleHasEnded();
        if (newPhase == Phase.Ended) revert WrongPhase();
        if (newPhase != Phase.Closed && !drawer.locked()) revert TraitTableNotLocked();
        phase = newPhase;
        emit PhaseChanged(newPhase);
    }

    function setAllowlistRoot(bytes32 root) external onlyOwner {
        if (phase == Phase.Ended) revert SaleHasEnded();
        allowlistRoot = root;
        emit AllowlistRootSet(root);
    }

    /// @notice End the sale for good, sold out or not. The supply is final from here on.
    function endSale() external onlyOwner {
        if (phase == Phase.Ended) revert SaleHasEnded();
        if (_totalMinted() == 0) revert NothingMinted();
        phase = Phase.Ended;
        emit PhaseChanged(Phase.Ended);
    }

    /// @notice Request the random seed that opens every box. The drawer refuses to redraw.
    function requestReveal() external onlyOwner returns (uint256 requestId) {
        if (phase != Phase.Ended) revert WrongPhase();
        requestId = drawer.requestSeed();
        emit RevealRequested(requestId);
    }

    /// @notice Publish the composed images, for example "ipfs://<CID>/". Can be corrected until frozen.
    function setBaseURI(string calldata baseURI) external onlyOwner {
        if (!drawer.revealed()) revert NotRevealed();
        if (metadataFrozen) revert MetadataIsFrozen();
        if (bytes(baseURI).length == 0) revert EmptyBaseURI();
        _revealedBaseURI = baseURI;
        emit BatchMetadataUpdate(_startTokenId(), _totalMinted());
    }

    /// @notice Make the published metadata permanent.
    function freezeMetadata() external onlyOwner {
        if (metadataFrozen) revert MetadataIsFrozen();
        if (bytes(_revealedBaseURI).length == 0) revert EmptyBaseURI();
        metadataFrozen = true;
        emit MetadataFrozen(_revealedBaseURI);
    }

    function setDefaultRoyalty(address receiver, uint96 bps) external onlyOwner {
        _setDefaultRoyalty(receiver, bps);
    }

    function withdraw() external onlyOwner {
        uint256 amount = address(this).balance;
        address to = owner();
        emit Withdrawn(to, amount);
        Address.sendValue(payable(to), amount);
    }

    // ------------------------------------------------------------------ views

    /// @notice The traits drawn for a token. Compare with the published image to verify it.
    function traitsOf(uint256 tokenId) external view returns (string[] memory categories, string[] memory options) {
        if (!_exists(tokenId)) revert OwnerQueryForNonexistentToken();
        return drawer.drawNames(tokenId);
    }

    function tokenURI(uint256 tokenId) public view override(ERC721A) returns (string memory) {
        if (!_exists(tokenId)) revert URIQueryForNonexistentToken();
        if (bytes(_revealedBaseURI).length == 0) return boxURI;
        return string.concat(_revealedBaseURI, _toString(tokenId), ".json");
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC721A, ERC2981) returns (bool) {
        return interfaceId == ERC4906_INTERFACE_ID || ERC721A.supportsInterface(interfaceId)
            || ERC2981.supportsInterface(interfaceId);
    }

    /// @dev Token ids start at 1.
    function _startTokenId() internal pure override returns (uint256) {
        return 1;
    }
}
