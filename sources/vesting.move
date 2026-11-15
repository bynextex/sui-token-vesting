module sui_token_vesting::vesting {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::balance::{Self, Balance};
    use sui::coin::{Self, Coin};
    use sui::clock::{Self, Clock};
    use sui::event;
    use sui::transfer;

    /// Error codes
    const EInvalidSchedule: u64 = 1;
    const ECliffNotReached: u64 = 2;
    const ENoReleasableAmount: u64 = 3;
    const ENotBeneficiary: u64 = 4;
    const ENotSender: u64 = 5;
    const ENotCancelable: u64 = 6;
    const EZeroDeposit: u64 = 7;

    /// Represents an active vesting schedule holding locked coins.
    struct VestingSchedule<phantom T> has key, store {
        id: UID,
        sender: address,
        beneficiary: address,
        total_amount: u64,
        released_amount: u64,
        start_time_ms: u64,
        cliff_time_ms: u64,
        end_time_ms: u64,
        cancelable: bool,
        balance: Balance<T>,
    }

    /// Emitted when a new vesting schedule is created.
    struct VestingCreated has copy, drop {
        vesting_id: ID,
        sender: address,
        beneficiary: address,
        total_amount: u64,
        start_time_ms: u64,
        cliff_time_ms: u64,
        end_time_ms: u64,
        cancelable: bool,
    }

    /// Emitted when a beneficiary claims vested tokens.
    struct TokensClaimed has copy, drop {
        vesting_id: ID,
        beneficiary: address,
        amount: u64,
        total_released: u64,
        remaining_balance: u64,
    }

    /// Emitted when a cancelable vesting schedule is terminated early by the funder.
    struct VestingCancelled has copy, drop {
        vesting_id: ID,
        sender: address,
        beneficiary: address,
        refunded_to_sender: u64,
        paid_to_beneficiary: u64,
    }

    /// Create a new linear vesting schedule.
    ///
    /// Parameters:
    /// - `coins`: The tokens to be locked into the vesting vault.
    /// - `beneficiary`: The recipient address entitled to claim vested tokens.
    /// - `start_time_ms`: Unix timestamp in milliseconds when vesting begins.
    /// - `cliff_time_ms`: Unix timestamp in milliseconds before which no tokens can be claimed.
    /// - `end_time_ms`: Unix timestamp in milliseconds when all tokens become fully vested.
    /// - `cancelable`: Whether the sender retains the right to cancel unvested allocations.
    public fun create_vesting<T>(
        coins: Coin<T>,
        beneficiary: address,
        start_time_ms: u64,
        cliff_time_ms: u64,
        end_time_ms: u64,
        cancelable: bool,
        ctx: &mut TxContext
    ) {
        let deposit_amount = coin::value(&coins);
        assert!(deposit_amount > 0, EZeroDeposit);
        assert!(start_time_ms <= cliff_time_ms, EInvalidSchedule);
        assert!(cliff_time_ms <= end_time_ms, EInvalidSchedule);
        assert!(start_time_ms < end_time_ms, EInvalidSchedule);

        let sender = tx_context::sender(ctx);
        let schedule = VestingSchedule<T> {
            id: object::new(ctx),
            sender,
            beneficiary,
            total_amount: deposit_amount,
            released_amount: 0,
            start_time_ms,
            cliff_time_ms,
            end_time_ms,
            cancelable,
            balance: coin::into_balance(coins),
        };

        event::emit(VestingCreated {
            vesting_id: object::id(&schedule),
            sender,
            beneficiary,
            total_amount: deposit_amount,
            start_time_ms,
            cliff_time_ms,
            end_time_ms,
            cancelable,
        });

        transfer::share_object(schedule);
    }

    /// Claim all currently vested tokens from the schedule.
    /// Can only be invoked by the designated beneficiary.
    public fun claim<T>(
        schedule: &mut VestingSchedule<T>,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let caller = tx_context::sender(ctx);
        assert!(caller == schedule.beneficiary, ENotBeneficiary);

        let current_time = clock::timestamp_ms(clock);
        assert!(current_time >= schedule.cliff_time_ms, ECliffNotReached);

        let releasable = calculate_releasable(schedule, current_time);
        assert!(releasable > 0, ENoReleasableAmount);

        schedule.released_amount = schedule.released_amount + releasable;
        let payout_balance = balance::split(&mut schedule.balance, releasable);
        let payout_coin = coin::from_balance(payout_balance, ctx);

        event::emit(TokensClaimed {
            vesting_id: object::id(schedule),
            beneficiary: schedule.beneficiary,
            amount: releasable,
            total_released: schedule.released_amount,
            remaining_balance: balance::value(&schedule.balance),
        });

        transfer::public_transfer(payout_coin, schedule.beneficiary);
    }

    /// Cancel an active vesting schedule.
    ///
    /// Callable only by the original sender if cancelable was enabled at creation.
    /// Any accrued vested tokens up to the cancellation timestamp are sent to the beneficiary;
    /// remaining unvested tokens are refunded to the sender.
    public fun cancel<T>(
        schedule: &mut VestingSchedule<T>,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let caller = tx_context::sender(ctx);
        assert!(caller == schedule.sender, ENotSender);
        assert!(schedule.cancelable, ENotCancelable);

        let current_time = clock::timestamp_ms(clock);
        let vested_to_pay = 0;

        if (current_time >= schedule.cliff_time_ms) {
            vested_to_pay = calculate_releasable(schedule, current_time);
        };

        if (vested_to_pay > 0) {
            schedule.released_amount = schedule.released_amount + vested_to_pay;
            let beneficiary_balance = balance::split(&mut schedule.balance, vested_to_pay);
            let beneficiary_coin = coin::from_balance(beneficiary_balance, ctx);
            transfer::public_transfer(beneficiary_coin, schedule.beneficiary);
        };

        let remaining = balance::value(&schedule.balance);
        if (remaining > 0) {
            let refund_balance = balance::withdraw_all(&mut schedule.balance);
            let refund_coin = coin::from_balance(refund_balance, ctx);
            transfer::public_transfer(refund_coin, schedule.sender);
        };

        event::emit(VestingCancelled {
            vesting_id: object::id(schedule),
            sender: schedule.sender,
            beneficiary: schedule.beneficiary,
            refunded_to_sender: remaining,
            paid_to_beneficiary: vested_to_pay,
        });
    }

    /// Calculate currently vested token quantity based on timestamp.
    public fun calculate_vested_amount<T>(
        schedule: &VestingSchedule<T>,
        current_time_ms: u64
    ): u64 {
        if (current_time_ms < schedule.cliff_time_ms) {
            return 0
        };

        if (current_time_ms >= schedule.end_time_ms) {
            return schedule.total_amount
        };

        let duration = schedule.end_time_ms - schedule.start_time_ms;
        let elapsed = current_time_ms - schedule.start_time_ms;

        // Linear interpolation: (total_amount * elapsed) / duration
        (((schedule.total_amount as u128) * (elapsed as u128) / (duration as u128)) as u64)
    }

    /// Calculate releasable amount (vested minus already claimed).
    public fun calculate_releasable<T>(
        schedule: &VestingSchedule<T>,
        current_time_ms: u64
    ): u64 {
        let vested = calculate_vested_amount(schedule, current_time_ms);
        if (vested > schedule.released_amount) {
            vested - schedule.released_amount
        } else {
            0
        }
    }

    // View / Getter functions

    public fun total_amount<T>(schedule: &VestingSchedule<T>): u64 {
        schedule.total_amount
    }

    public fun released_amount<T>(schedule: &VestingSchedule<T>): u64 {
        schedule.released_amount
    }

    public fun remaining_balance<T>(schedule: &VestingSchedule<T>): u64 {
        balance::value(&schedule.balance)
    }

    public fun beneficiary<T>(schedule: &VestingSchedule<T>): address {
        schedule.beneficiary
    }

    public fun sender<T>(schedule: &VestingSchedule<T>): address {
        schedule.sender
    }

    public fun start_time_ms<T>(schedule: &VestingSchedule<T>): u64 {
        schedule.start_time_ms
    }

    public fun cliff_time_ms<T>(schedule: &VestingSchedule<T>): u64 {
        schedule.cliff_time_ms
    }

    public fun end_time_ms<T>(schedule: &VestingSchedule<T>): u64 {
        schedule.end_time_ms
    }

    public fun is_cancelable<T>(schedule: &VestingSchedule<T>): bool {
        schedule.cancelable
    }
}
