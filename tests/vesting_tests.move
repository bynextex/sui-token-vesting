#[test_only]
module sui_token_vesting::vesting_tests {
    use sui::test_scenario::{Self as ts, Scenario};
    use sui::coin::{Self, Coin};
    use sui::sui::SUI;
    use sui::clock::{Self, Clock};
    use sui_token_vesting::vesting::{
        Self,
        VestingSchedule
    };

    const ALICE: address = @0xA11CE;
    const BOB: address = @0xB0B;

    const TOTAL_TOKENS: u64 = 1_000_000_000; // 1,000 SUI
    const ONE_DAY_MS: u64 = 86_400_000;
    const START_TIME: u64 = 1_000_000_000;
    const CLIFF_TIME: u64 = 1_000_000_000 + (30 * ONE_DAY_MS);  // 30 days cliff
    const END_TIME: u64 = 1_000_000_000 + (100 * ONE_DAY_MS);   // 100 days total

    #[test]
    fun test_create_and_linear_vesting_flow() {
        let mut scenario = ts::begin(ALICE);

        // Setup clock
        let mut clock = clock::create_for_testing(ts::ctx(&mut scenario));
        clock::set_for_testing(&mut clock, START_TIME);

        // Step 1: Alice creates a vesting schedule for Bob
        ts::next_tx(&mut scenario, ALICE);
        {
            let coins = coin::mint_for_testing<SUI>(TOTAL_TOKENS, ts::ctx(&mut scenario));
            vesting::create_vesting(
                coins,
                BOB,
                START_TIME,
                CLIFF_TIME,
                END_TIME,
                true,
                ts::ctx(&mut scenario)
            );
        };

        // Step 2: Advance time before cliff (Day 15). Releasable should be 0.
        ts::next_tx(&mut scenario, BOB);
        {
            clock::set_for_testing(&mut clock, START_TIME + (15 * ONE_DAY_MS));
            let schedule = ts::take_shared<VestingSchedule<SUI>>(&scenario);

            assert!(vesting::total_amount(&schedule) == TOTAL_TOKENS, 0);
            assert!(vesting::released_amount(&schedule) == 0, 1);
            assert!(vesting::calculate_releasable(&schedule, clock::timestamp_ms(&clock)) == 0, 2);

            ts::return_shared(schedule);
        };

        // Step 3: Advance to Day 50 (past cliff, halfway through vesting).
        // 50% of tokens should be releasable.
        ts::next_tx(&mut scenario, BOB);
        {
            clock::set_for_testing(&mut clock, START_TIME + (50 * ONE_DAY_MS));
            let mut schedule = ts::take_shared<VestingSchedule<SUI>>(&scenario);

            let expected_releasable = 500_000_000;
            let releasable = vesting::calculate_releasable(&schedule, clock::timestamp_ms(&clock));
            assert!(releasable == expected_releasable, 3);

            // Bob claims
            vesting::claim(&mut schedule, &clock, ts::ctx(&mut scenario));

            assert!(vesting::released_amount(&schedule) == expected_releasable, 4);
            assert!(vesting::remaining_balance(&schedule) == TOTAL_TOKENS - expected_releasable, 5);

            ts::return_shared(schedule);
        };

        // Verify Bob received his claimed coins
        ts::next_tx(&mut scenario, BOB);
        {
            let payout = ts::take_from_sender<Coin<SUI>>(&scenario);
            assert!(coin::value(&payout) == 500_000_000, 6);
            ts::return_to_sender(&scenario, payout);
        };

        // Step 4: Advance past end time (Day 105). Remaining 50% should be claimable.
        ts::next_tx(&mut scenario, BOB);
        {
            clock::set_for_testing(&mut clock, START_TIME + (105 * ONE_DAY_MS));
            let mut schedule = ts::take_shared<VestingSchedule<SUI>>(&scenario);

            let releasable = vesting::calculate_releasable(&schedule, clock::timestamp_ms(&clock));
            assert!(releasable == 500_000_000, 7);

            vesting::claim(&mut schedule, &clock, ts::ctx(&mut scenario));

            assert!(vesting::released_amount(&schedule) == TOTAL_TOKENS, 8);
            assert!(vesting::remaining_balance(&schedule) == 0, 9);

            ts::return_shared(schedule);
        };

        // Verify Bob has second payout
        ts::next_tx(&mut scenario, BOB);
        {
            let payout = ts::take_from_sender<Coin<SUI>>(&scenario);
            assert!(coin::value(&payout) == 500_000_000, 10);
            ts::return_to_sender(&scenario, payout);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    #[test]
    fun test_cancel_vesting_refunds_sender() {
        let mut scenario = ts::begin(ALICE);
        let mut clock = clock::create_for_testing(ts::ctx(&mut scenario));
        clock::set_for_testing(&mut clock, START_TIME);

        // Alice creates vesting
        ts::next_tx(&mut scenario, ALICE);
        {
            let coins = coin::mint_for_testing<SUI>(TOTAL_TOKENS, ts::ctx(&mut scenario));
            vesting::create_vesting(
                coins,
                BOB,
                START_TIME,
                CLIFF_TIME,
                END_TIME,
                true, // cancelable
                ts::ctx(&mut scenario)
            );
        };

        // Advance to Day 50 (50% vested)
        ts::next_tx(&mut scenario, ALICE);
        {
            clock::set_for_testing(&mut clock, START_TIME + (50 * ONE_DAY_MS));
            let mut schedule = ts::take_shared<VestingSchedule<SUI>>(&scenario);

            // Alice cancels
            vesting::cancel(&mut schedule, &clock, ts::ctx(&mut scenario));

            assert!(vesting::remaining_balance(&schedule) == 0, 11);
            ts::return_shared(schedule);
        };

        // Check Alice got refunded unvested portion (500_000_000)
        ts::next_tx(&mut scenario, ALICE);
        {
            let refund = ts::take_from_sender<Coin<SUI>>(&scenario);
            assert!(coin::value(&refund) == 500_000_000, 12);
            ts::return_to_sender(&scenario, refund);
        };

        // Check Bob received accrued vested portion (500_000_000)
        ts::next_tx(&mut scenario, BOB);
        {
            let payout = ts::take_from_sender<Coin<SUI>>(&scenario);
            assert!(coin::value(&payout) == 500_000_000, 13);
            ts::return_to_sender(&scenario, payout);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }
}
