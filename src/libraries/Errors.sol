// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

library Errors {
    // Transfer
    error RootNonTransferable();
    error UseTransferToken();
    error CannotTransferRoot();
    error SelfTransfer();
    error ZeroAddress();
    error NotHolder();

    // Identity
    error NoRootIdentity();
    error AlreadyHasRoot();
    error RootDeactivated();
    error InvalidExpiry();

    // Profile
    error AlreadyMintedProfile();
    error RecipientHasNoRoot();
    error RecipientAlreadyHasProfile();
    error ProfileNameRequired();
    error ProfileUsernameRequired();
    error ProfileUsernameTaken();
    error ProfileUsernameTooShort();
    error ProfileUsernameTooLong();
    error InvalidProfileUsernameChar();
    error NotProfileOwner();
    error ProfileNotFound();
    error InvalidLinkIndex();
    error NoPendingProfileTransfer();
    error NotPendingProfileRecipient();

    // Token
    error NotToken();
    error TokenExpired();
    error InvalidTokenId();
    error IdSpaceExhausted();

    // Attestation
    error CannotAttestOwnToken();
    error AlreadyAttested();
    error NotYourAttestation();
    error AlreadyRevoked();
    error AttestationExpired();
    error TokenExpiresTooSoon();
    error NoActiveAttestation();

    // Flag
    error AlreadyFlaggedByRoot();
    error CannotFlagOwnToken();
    error RootTooNew();

    // Admin
    error NotAdmin();
    error OnlyProfileSystem();
    error OnlyIdentitySystem();
    error ProfileSystemAlreadySet();

    // Dev fee
    error NotDev();
    error NotPendingDev();
    error DevFeeTooHigh();
    error DevFeeTransferFailed();
}
