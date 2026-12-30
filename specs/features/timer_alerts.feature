Feature: Time's Up Alerts
  Scenario: The alerts are on by default
    Then Time's Up Alerts are enabled

  Scenario: Automatic break schedules distinct alerts for the focus and break deadlines
    Given a two-minute task timer with automatic break is running
    Then the focus alert is due at second 120
    And the break alert is due at second 180
    When I reconcile pending timer alerts
    And I turn Time's Up Alerts off
    Then all pending timer alerts are cancelled
    When I turn Time's Up Alerts on
    Then the focus alert is due at second 120
    And the break alert is due at second 180

  Scenario: Timer alerts are Time Sensitive
    Given a two-minute task timer with automatic break is running
    Then the focus alert is Time Sensitive
    And the break alert is Time Sensitive

  Scenario: Keep counting schedules a focus alert but no automatic break alert
    Given a two-minute task timer with keep counting is running
    Then the focus alert is due at second 120
    And no break alert is due

  Scenario: Pausing cancels alerts and resuming moves the deadlines
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And I pause the timer at second 30
    Then all pending timer alerts are cancelled
    When I resume the timer at second 90
    Then the focus alert is due at second 180
    And the break alert is due at second 240
    And the focus alert keeps its original identifier

  Scenario: The dial's selected length determines the next focus deadline
    Given a task timer with its dial set to three minutes is ready
    Then no focus alert is due
    When I start the alert test timer
    Then the focus alert is due at second 180

  Scenario: The next block uses the adjusted dial and replaces the old requests
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And I end the timer early by stopping
    And I reopen the same timer with a three-minute dial
    And I start the alert test timer
    Then the focus alert is due at second 195
    And the break alert is due at second 255
    And the previous session's pending alert identifiers are cancelled

  Scenario: Stopping early cancels the session alerts
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And I end the timer early by stopping
    Then all pending timer alerts are cancelled

  Scenario: Completing early cancels the session alerts
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And I end the timer early by completing
    Then all pending timer alerts are cancelled

  Scenario: Relaunch keeps the existing requests without scheduling duplicates
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And I reopen the alert test engine
    Then the focus alert is due at second 120
    And the break alert is due at second 180
    And the pending timer alerts need no changes

  Scenario: A replacement task cancels the previous session's alerts
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And I replace the running task timer
    Then all pending timer alerts are cancelled

  Scenario: Turning alerts back on during a running break schedules its end
    Given a two-minute task timer with automatic break is running
    When I turn Time's Up Alerts off
    And the timer enters its break at second 120
    Then no break alert is due
    When I turn Time's Up Alerts on
    Then no focus alert is due
    And the break alert is due at second 180

  Scenario: The system can deliver at the same moment the app enters the break
    Given a two-minute task timer with automatic break is running
    When I reconcile pending timer alerts
    And the timer enters its break at second 120
    Then the pending timer alerts need no changes

  Scenario: Skipping the break cancels its scheduled alert
    Given a two-minute task timer with automatic break is running
    When the timer enters its break at second 120
    And I reconcile pending timer alerts
    And I skip the break for the alert test
    Then all pending timer alerts are cancelled

  Scenario: Taking a break after flow overtime schedules only the break alert
    Given a two-minute task timer with keep counting is running
    When I start a manual break after 30 seconds of flow overtime
    Then no focus alert is due
    And the break alert is due at second 210

  Scenario: A changed task title replaces its pending alert
    Given a two-minute task timer with keep counting is running
    When I reconcile pending timer alerts
    And I change the running timer's selected task
    Then the replacement focus alert uses the new task title
    And the focus alert keeps its original identifier

  Scenario: Natural timer transitions keep alerts eligible for delivery
    Given a two-minute task timer with automatic break is running
    When the timer enters its break at second 120
    And the break reaches its deadline
    Then the timer acknowledgment has not changed since focus started

  Scenario: A manual break acknowledges the focus alert
    Given a two-minute task timer with keep counting is running
    When I start a break after the focus deadline
    Then timer alerts through that action are acknowledged

  Scenario: Continuing into another focus acknowledges the previous alert
    Given a two-minute task timer with keep counting is running
    When I start next focus after the focus deadline
    Then timer alerts through that action are acknowledged

  Scenario: Skipping a break acknowledges the previous alert
    Given a two-minute task timer with keep counting is running
    When I skip the break after the focus deadline
    Then timer alerts through that action are acknowledged

  Scenario: Completing a task acknowledges its timer alert
    Given a two-minute task timer with keep counting is running
    When I complete the task after the focus deadline
    Then timer alerts through that action are acknowledged

  Scenario: Stopping a timer acknowledges its alert
    Given a two-minute task timer with keep counting is running
    When I stop the timer after the focus deadline
    Then timer alerts through that action are acknowledged

  Scenario: Completing another task from a reminder leaves the focus alert
    Given a two-minute task timer with keep counting is running
    When I complete an unrelated task from a reminder after the focus deadline
    Then the timer acknowledgment has not changed since focus started

  Scenario: Completing another task from the widget leaves the focus alert
    Given a two-minute task timer with keep counting is running
    When I complete an unrelated task from the widget after the focus deadline
    Then the timer acknowledgment has not changed since focus started

  Scenario: Completing another queue item leaves the focus alert
    Given a two-minute task timer with keep counting is running
    When I complete an unrelated queue item after the focus deadline
    Then the timer acknowledgment has not changed since focus started

  Scenario: Completing the break's task from the timer acknowledges its alert
    Given a two-minute task timer with automatic break is running
    When the timer enters its break at second 120
    And I complete the break task from the timer thirty seconds later
    Then timer alerts through that action are acknowledged

  Scenario: Completing the break's queue item acknowledges its alert
    Given a two-minute queue timer with automatic break is running
    When the timer enters its break at second 120
    And I complete the break queue item thirty seconds later
    Then timer alerts through that action are acknowledged

  Scenario: Mark Complete on a reminder first brings the timer up to date
    Given an empty planning workspace at reference time
    When I add an important task "Write the report" due in 1 hours
    And I launch focus on "Write the report"
    And 660 minutes pass without timer reconciliation
    And I mark "Write the report" complete from its reminder
    Then "Write the report" was completed 660 minutes after the start
    And task "Write the report" should have 25 recorded actual minutes
    And the Pomodoro phase should be ready
