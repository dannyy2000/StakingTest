// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.26;

import  "forge-std/Test.sol";
import {StakingRewards, IERC20} from "src/Staking.sol";
import {MockERC20} from "test/MockErc20.sol";

contract StakingTest is Test {
    StakingRewards staking;
    MockERC20 stakingToken;
    MockERC20 rewardToken;

    address owner = makeAddr("owner");
    address bob = makeAddr("bob");
    address dso = makeAddr("dso");

    function setUp() public {
        vm.startPrank(owner);
        stakingToken = new MockERC20();
        rewardToken = new MockERC20();
        staking = new StakingRewards(address(stakingToken), address(rewardToken));
        vm.stopPrank();
    }

    function test_alwaysPass() public {
        assertEq(staking.owner(), owner, "Wrong owner set");
        assertEq(address(staking.stakingToken()), address(stakingToken), "Wrong staking token address");
        assertEq(address(staking.rewardsToken()), address(rewardToken), "Wrong reward token address");

        assertTrue(true);
    }

    function test_cannot_stake_amount0() public {
        deal(address(stakingToken), bob, 10e18);
        // start prank to assume user is making subsequent calls
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);

        // we are expecting a revert if we deposit/stake zero
        vm.expectRevert("amount = 0");
        staking.stake(0);
        vm.stopPrank();
    }

    function test_can_stake_successfully() public {
        deal(address(stakingToken), bob, 10e18);
        // start prank to assume user is making subsequent calls
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        uint256 _totalSupplyBeforeStaking = staking.totalSupply();
        staking.stake(5e18);
        assertEq(staking.balanceOf(bob), 5e18, "Amounts do not match");
        assertEq(staking.totalSupply(), _totalSupplyBeforeStaking + 5e18, "totalsupply didnt update correctly");
    }

    function  test_cannot_withdraw_amount0() public {
        vm.prank(bob);
        vm.expectRevert("amount = 0");
        staking.withdraw(0);
    }

    function test_can_withdraw_deposited_amount() public {
        test_can_stake_successfully();

        uint256 userStakebefore = staking.balanceOf(bob);
        uint256 totalSupplyBefore = staking.totalSupply();
        staking.withdraw(2e18);
        assertEq(staking.balanceOf(bob), userStakebefore - 2e18, "Balance didnt update correctly");
        assertLt(staking.totalSupply(), totalSupplyBefore, "total supply didnt update correctly");

    }

    function test_notify_Rewards() public {
        // check that it reverts if non owner tried to set duration
        vm.expectRevert("not authorized");
        staking.setRewardsDuration(1 weeks);

        // simulate owner calls setReward successfully
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        assertEq(staking.duration(), 1 weeks, "duration not updated correctly");
        // log block.timestamp
        console.log("current time", block.timestamp);
        // move time foward 
        vm.warp(block.timestamp + 200);
        // notify rewards 
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner); 
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        
        // trigger revert
        vm.expectRevert("reward rate = 0");
        staking.notifyRewardAmount(1);
    
        // trigger second revert
        vm.expectRevert("reward amount > balance");
        staking.notifyRewardAmount(200 ether);

        // trigger first type of flow success
        staking.notifyRewardAmount(100 ether);
        uint256 initialFinish = staking.finishAt();
        uint256 initialRate = staking.rewardRate();
        assertEq(initialRate, uint256(100 ether)/uint256(1 weeks));
        assertEq(initialFinish, uint256(block.timestamp) + uint256(1 weeks));
        assertEq(staking.updatedAt(), block.timestamp);
    
        // trigger setRewards distribution revert
        vm.expectRevert("reward duration not finished");
        staking.setRewardsDuration(1 weeks);


         // move time forward but still before finishAt

        vm.warp(block.timestamp + 3 days);
        assertLt(block.timestamp, initialFinish);


        // add new rewards while old program is still running
        deal(address(rewardToken), owner, 50 ether);
       IERC20(address(rewardToken)).transfer(address(staking), 50 ether);
        staking.notifyRewardAmount(50 ether);

        uint256 remainingRewards = (initialFinish - block.timestamp) * initialRate;
        uint256 expectedRate = (50 ether + remainingRewards) / (1 weeks);
        assertEq(staking.rewardRate(), expectedRate, "else branch calculation failed");

        



    
    }


    function test_get_rewards() public {
      deal(address(rewardToken), owner, 100 ether);
      vm.startPrank(owner);
      rewardToken.transfer(address(staking),100 ether);
      staking.setRewardsDuration(7 days);
      staking.notifyRewardAmount(100 ether);
      vm.stopPrank();

      deal(address(stakingToken),bob,20 ether);
      vm.startPrank(bob);
      stakingToken.approve(address(staking),20 ether);
      staking.stake(20 ether);
      vm.stopPrank();


      vm.warp(block.timestamp + 3 days);
 
      uint256 bobRewardsBefore = rewardToken.balanceOf(bob);
      console.log(bobRewardsBefore);
      vm.startPrank(bob);
      staking.getReward();
      uint256 bobRewardsAfter = rewardToken.balanceOf(bob);
      console.log(bobRewardsAfter);


      assertGt(bobRewardsAfter, bobRewardsBefore,"Alice did not receive rewards");
      assertEq(staking.rewards(bob), 0, "Rewards not cleared after claim");


}

  function test_earned() public {
    deal(address(rewardToken), owner, 70 ether);
      vm.startPrank(owner);
      rewardToken.transfer(address(staking),70 ether);
      staking.setRewardsDuration(7 days);
      staking.notifyRewardAmount(70 ether);
      vm.stopPrank();

      deal(address(stakingToken),bob,10 ether);
      vm.startPrank(bob);
      stakingToken.approve(address(staking),10 ether);
      staking.stake(10 ether);
      vm.stopPrank();


      vm.warp(block.timestamp + 1 days);

    uint256 rewardRate = staking.rewardRate(); 
    uint256 elapsed = block.timestamp - staking.updatedAt();
    uint256 totalSupply = staking.totalSupply();

    uint256 rpt = (rewardRate * elapsed * 1e18) / totalSupply;

   
    uint256 expected = (staking.balanceOf(bob) * rpt) / 1e18;

   
    uint256 actual = staking.earned(bob);
    assertEq(actual, expected, "earned calculation mismatch");

  }

  function test_lastTimeRewardApplicable() public {
    deal(address(rewardToken), owner, 70 ether);
    vm.startPrank(owner);
    rewardToken.transfer(address(staking), 70 ether);
    staking.setRewardsDuration(7 days);
    staking.notifyRewardAmount(70 ether);
    vm.stopPrank();

    uint256 finish = staking.finishAt();

    vm.warp(block.timestamp + 1 days);
    uint256 resultBefore = staking.lastTimeRewardApplicable();
    assertEq(resultBefore, block.timestamp, "should use current time before finishAt");

    vm.warp(finish + 3 days);
    uint256 resultAfter = staking.lastTimeRewardApplicable();
    assertEq(resultAfter, finish, "should cap at finishAt after rewards ended");
}

function test_rewardPerToken() public {
    deal(address(rewardToken), owner, 70 ether);
    vm.startPrank(owner);
    rewardToken.transfer(address(staking), 70 ether);
    staking.setRewardsDuration(7 days);
    staking.notifyRewardAmount(70 ether);
    vm.stopPrank();

    deal(address(stakingToken), bob, 10 ether);
    vm.startPrank(bob);
    stakingToken.approve(address(staking), 10 ether);
    staking.stake(10 ether);
    vm.stopPrank();

    vm.warp(block.timestamp + 1 days);

    uint256 rpt = staking.rewardPerToken();
    uint256 rewardRate = 70 ether / uint256(7 days);


    uint256 elapsed = 1 days;
    uint256 expected = (rewardRate * elapsed * 1e18) / staking.totalSupply();

    assertEq(rpt, expected, "rewardPerToken calculation is wrong");
}



}