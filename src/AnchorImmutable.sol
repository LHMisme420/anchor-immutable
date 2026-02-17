// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IVerifier {
    function verifyProof(
        uint256[2] calldata _pA,
        uint256[2][2] calldata _pB,
        uint256[2] calldata _pC,
        uint256[1] calldata _pubSignals
    ) external view returns (bool);
}

contract AnchorImmutable {
    // 🔒 permanently fixed at deployment
    IVerifier public immutable VERIFIER;

    event EpochAnchored(
        bytes32 indexed epochId,
        uint256 score,
        string verdict,
        bytes32 proofHash,
        address indexed sender
    );

    constructor(address verifierAddress) {
        require(verifierAddress != address(0), "verifier zero");
        VERIFIER = IVerifier(verifierAddress);
    }

    function anchorEpoch(
        bytes32 epochId,
        uint256 score,
        string calldata verdict,
        uint256[2] calldata a,
        uint256[2][2] calldata b,
        uint256[2] calldata c,
        uint256[1] calldata input
    ) external {
        bool ok = VERIFIER.verifyProof(a, b, c, input);
        require(ok, "invalid proof");

        bytes32 proofHash = keccak256(abi.encodePacked(a, b, c, input));

        emit EpochAnchored(epochId, score, verdict, proofHash, msg.sender);
    }
}
