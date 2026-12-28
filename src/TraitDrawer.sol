// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {IVRFCoordinatorV2Plus} from "@chainlink/contracts/src/v0.8/vrf/interfaces/IVRFCoordinatorV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/libraries/VRFV2PlusClient.sol";
import {ITraitDrawer} from "./interfaces/ITraitDrawer.sol";

/// @title TraitDrawer
/// @notice Holds the rarity table and draws every NFT's traits from one Chainlink VRF seed.
/// @dev Draws are computed, not stored: anyone can recompute them from the seed and the table.
///
/// This contract deliberately does not inherit Chainlink's VRFConsumerBaseV2Plus. That base lets
/// the owner replace the coordinator, which would let the owner supply their own "random" seed.
/// Here the coordinator is immutable, and so are the callback gas limit and confirmations: an owner
/// able to make the callback fail could look at the result and ask for another one.
contract TraitDrawer is ITraitDrawer, Ownable2Step {
    struct VRFConfig {
        uint256 subscriptionId;
        bytes32 keyHash;
        bool nativePayment;
    }

    struct Category {
        string name;
        string[] options;
        uint16[] weights;
    }

    /// @notice The weights of every category add up to this, so a weight of 100 means 1%.
    uint256 public constant TOTAL_WEIGHT = 10_000;
    uint32 public constant CALLBACK_GAS_LIMIT = 100_000;
    uint16 public constant REQUEST_CONFIRMATIONS = 3;
    /// @notice An underfunded VRF request expires after 24 hours; only then may it be repeated.
    uint256 public constant RETRY_DELAY = 25 hours;

    IVRFCoordinatorV2Plus public immutable coordinator;

    VRFConfig public vrfConfig;
    address public nft;
    bool public locked;
    bool public revealed;
    uint256 public seed;
    uint256 public lastRequestAt;
    mapping(uint256 requestId => bool) public isRequest;

    Category[] private _categories;

    event NFTSet(address indexed nft);
    event VRFConfigSet(uint256 subscriptionId, bytes32 keyHash, bool nativePayment);
    event CategoryAdded(uint256 indexed index, string name, uint256 optionCount);
    event TableLocked(uint256 categoryCount);
    event SeedRequested(uint256 indexed requestId);
    event SeedReceived(uint256 indexed requestId, uint256 seed);

    error ZeroAddress();
    error NFTAlreadySet();
    error OnlyNFT();
    error OnlyCoordinator();
    error TableIsLocked();
    error TableNotReady();
    error InvalidCategory();
    error InvalidTotalWeight(uint256 total);
    error AlreadyRevealed();
    error NotRevealed();
    error RequestPending();
    error UnknownRequest();

    constructor(address initialOwner, address coordinator_, VRFConfig memory config) Ownable(initialOwner) {
        if (coordinator_ == address(0)) revert ZeroAddress();
        coordinator = IVRFCoordinatorV2Plus(coordinator_);
        _setVRFConfig(config);
    }

    // ------------------------------------------------------------------ setup

    /// @notice Link the NFT contract. Works once.
    function setNFT(address nft_) external onlyOwner {
        if (nft_ == address(0)) revert ZeroAddress();
        if (nft != address(0)) revert NFTAlreadySet();
        nft = nft_;
        emit NFTSet(nft_);
    }

    /// @notice Change how VRF requests are paid for. This has no influence on the result.
    function setVRFConfig(VRFConfig calldata config) external onlyOwner {
        _setVRFConfig(config);
    }

    /// @notice Add a trait category. Weights are in basis points and must add up to TOTAL_WEIGHT.
    function addCategory(string calldata name, string[] calldata options, uint16[] calldata weights)
        external
        onlyOwner
    {
        if (locked) revert TableIsLocked();
        if (options.length == 0 || options.length > 256 || options.length != weights.length) {
            revert InvalidCategory();
        }

        uint256 total;
        for (uint256 i; i < weights.length; ++i) {
            total += weights[i];
        }
        if (total != TOTAL_WEIGHT) revert InvalidTotalWeight(total);

        Category storage category = _categories.push();
        category.name = name;
        category.weights = weights;
        for (uint256 i; i < options.length; ++i) {
            category.options.push(options[i]);
        }
        emit CategoryAdded(_categories.length - 1, name, options.length);
    }

    /// @notice Freeze the rarity table for good. The sale cannot open before this.
    function lockTable() external onlyOwner {
        if (locked) revert TableIsLocked();
        if (nft == address(0) || _categories.length == 0) revert TableNotReady();
        locked = true;
        emit TableLocked(_categories.length);
    }

    // ------------------------------------------------------------- randomness

    /// @inheritdoc ITraitDrawer
    function requestSeed() external returns (uint256 requestId) {
        if (msg.sender != nft) revert OnlyNFT();
        if (!locked) revert TableNotReady();
        if (revealed) revert AlreadyRevealed();
        if (lastRequestAt != 0 && block.timestamp < lastRequestAt + RETRY_DELAY) revert RequestPending();

        lastRequestAt = block.timestamp;
        requestId = coordinator.requestRandomWords(
            VRFV2PlusClient.RandomWordsRequest({
                keyHash: vrfConfig.keyHash,
                subId: vrfConfig.subscriptionId,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: CALLBACK_GAS_LIMIT,
                numWords: 1,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: vrfConfig.nativePayment})
                )
            })
        );
        isRequest[requestId] = true;
        emit SeedRequested(requestId);
    }

    /// @notice Called by the VRF coordinator. The first seed to arrive is final.
    function rawFulfillRandomWords(uint256 requestId, uint256[] calldata randomWords) external {
        if (msg.sender != address(coordinator)) revert OnlyCoordinator();
        if (!isRequest[requestId]) revert UnknownRequest();
        if (revealed) return;

        revealed = true;
        seed = randomWords[0];
        emit SeedReceived(requestId, randomWords[0]);
    }

    // ------------------------------------------------------------------ views

    /// @inheritdoc ITraitDrawer
    function draw(uint256 tokenId) public view returns (uint8[] memory options) {
        if (!revealed) revert NotRevealed();
        uint256 count = _categories.length;
        options = new uint8[](count);
        for (uint256 i; i < count; ++i) {
            uint256 roll = uint256(keccak256(abi.encode(seed, tokenId, i))) % TOTAL_WEIGHT;
            options[i] = _pick(_categories[i].weights, roll);
        }
    }

    /// @notice Draw `count` consecutive tokens at once, for the image script.
    function drawRange(uint256 firstTokenId, uint256 count) external view returns (uint8[][] memory result) {
        result = new uint8[][](count);
        for (uint256 i; i < count; ++i) {
            result[i] = draw(firstTokenId + i);
        }
    }

    /// @inheritdoc ITraitDrawer
    function drawNames(uint256 tokenId) external view returns (string[] memory categories, string[] memory options) {
        uint8[] memory drawn = draw(tokenId);
        categories = new string[](drawn.length);
        options = new string[](drawn.length);
        for (uint256 i; i < drawn.length; ++i) {
            categories[i] = _categories[i].name;
            options[i] = _categories[i].options[drawn[i]];
        }
    }

    function categoryCount() external view returns (uint256) {
        return _categories.length;
    }

    function getCategory(uint256 index) external view returns (Category memory) {
        return _categories[index];
    }

    // --------------------------------------------------------------- internal

    function _pick(uint16[] storage weights, uint256 roll) private view returns (uint8) {
        uint256 cumulative = 0;
        uint256 length = weights.length;
        for (uint256 i; i < length; ++i) {
            cumulative += weights[i];
            // forge-lint: disable-next-line(unsafe-typecast)
            if (roll < cumulative) return uint8(i); // at most 256 options, checked in addCategory
        }
        // Unreachable: roll < TOTAL_WEIGHT and the weights add up to TOTAL_WEIGHT.
        revert InvalidCategory();
    }

    function _setVRFConfig(VRFConfig memory config) private {
        vrfConfig = config;
        emit VRFConfigSet(config.subscriptionId, config.keyHash, config.nativePayment);
    }
}
