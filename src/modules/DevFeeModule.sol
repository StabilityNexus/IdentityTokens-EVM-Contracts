// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { Errors } from "../libraries/Errors.sol";
import { Events } from "../libraries/Events.sol";

abstract contract DevFeeModule {
    // devFee is a percentage of each transaction's gas fee; frontends compute the donation from it
    uint256 public constant MAX_DEV_FEE = 5000;

    address public dev;
    address public pendingDev;
    address public devFeeReceiver;
    uint256 public devFee;

    constructor(address _dev, address _devFeeReceiver, uint256 _devFee) {
        if (_dev == address(0) || _devFeeReceiver == address(0)) revert Errors.ZeroAddress();
        if (_devFee > MAX_DEV_FEE) revert Errors.DevFeeTooHigh();
        dev = _dev;
        devFeeReceiver = _devFeeReceiver;
        devFee = _devFee;
    }

    modifier onlyDev() {
        if (msg.sender != dev) revert Errors.NotDev();
        _;
    }

    /**
     * @notice Changes the suggested donation that frontends show. Only the dev can call this.
     * @param newDevFee Percentage of the gas fee, where 100 equals the gas fee. Can't be more than 5000.
     */
    function setDevFee(uint256 newDevFee) external onlyDev {
        if (newDevFee > MAX_DEV_FEE) revert Errors.DevFeeTooHigh();
        devFee = newDevFee;
        emit Events.DevFeeSet(newDevFee);
    }

    /**
     * @notice Changes where withdrawn donations go. Only the dev can call this.
     * @param receiver The address that will receive the donations.
     */
    function setDevFeeReceiver(address receiver) external onlyDev {
        if (receiver == address(0)) revert Errors.ZeroAddress();
        devFeeReceiver = receiver;
        emit Events.DevFeeReceiverSet(receiver);
    }

    /**
     * @notice Starts handing over the dev role. Only the dev can call this, and the new dev has to accept.
     * @param newDev The address to hand the role to. Use the zero address to cancel a pending handover.
     */
    function proposeDev(address newDev) external onlyDev {
        pendingDev = newDev;
        emit Events.DevTransferProposed(msg.sender, newDev);
    }

    /**
     * @notice Accepts the dev role. Only the address proposed in proposeDev can call this.
     */
    function acceptDev() external {
        if (msg.sender != pendingDev) revert Errors.NotPendingDev();
        emit Events.DevTransferred(dev, msg.sender);
        dev = msg.sender;
        pendingDev = address(0);
    }
}
