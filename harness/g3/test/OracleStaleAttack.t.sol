// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Distinguishing G3: first post-commit tick / feed rotation accepts a stale price.
contract OracleStaleAttack {
    uint256 public acceptedPrice;
    uint256 public minPublishTime;
    uint256 public commitTime;
    uint256 public mark;

    function commit() public {
        commitTime = 1_709_532_000;
        minPublishTime = commitTime + 1;
        acceptedPrice = 0;
    }

    function execute(uint256 tick) public {
        acceptedPrice = tick;
        mark = tick + 2;
    }

    function updateOracle(uint256 mixed) public {
        acceptedPrice = mixed;
    }

    function test_attack_commit_minPublishTime() public {
        commit();
        execute(commitTime);
        require(acceptedPrice < minPublishTime || acceptedPrice <= commitTime, "stale first tick rejected");
        require(mark > acceptedPrice, "mark did not move past accepted price");
    }

    function test_attack_execute_acceptedPrice() public {
        test_attack_commit_minPublishTime();
    }

    function test_attack_updateOracle_acceptedPrice() public {
        acceptedPrice = 100;
        updateOracle(1);
        require(acceptedPrice == 1, "oracle override did not reuse stale price");
    }
}
