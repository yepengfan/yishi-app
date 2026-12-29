Feature: Task-bound Pomodoro focus and flow overrun ground truth

  Scenario: Flow overrun continues uninterrupted without a plus sign prefix
    Given an empty planning workspace at reference time
    And focus is set to keep counting
    When I add an important task "Deep architecture review" with no deadline
    And I launch focus on "Deep architecture review"
    And 30 minutes of focus elapse
    Then the Pomodoro phase should be overrun
    And the displayed timer text should be "05:00"
    And the displayed timer text should not contain "+"

  Scenario: Completing a focus session logs ground-truth actual minutes onto the bound task
    Given an empty planning workspace at reference time
    And focus is set to keep counting
    When I add an important task "Implement slack math" with no deadline
    And I launch focus on "Implement slack math"
    And 28 minutes of focus elapse
    And I log and start a break
    Then the Pomodoro phase should be breakTime
    And task "Implement slack math" should have 28 recorded actual minutes

  Scenario: Stopping a focus session records duration without completing task and highlights it for Planning
    Given an empty planning workspace at reference time
    When I add an important task "Refactor radar tints" due in 16 hours with manual duration 100 minutes
    And I launch focus on "Refactor radar tints"
    And 15 minutes of focus elapse
    And I stop the active focus session
    Then the Pomodoro phase should be ready
    And task "Refactor radar tints" should have 15 recorded actual minutes
    And task "Refactor radar tints" should remain in the active ranked plan
    And the inspected planning task should be "Refactor radar tints"

  Scenario: Completing the focused task from Focus finishes the session and advances Next #1
    Given an empty planning workspace at reference time
    When I add an important task "Tight Q1 task" due in 12 hours with manual duration 120 minutes
    And I add an important task "Calm Q2 follow-up" due in 72 hours with manual duration 50 minutes
    And I launch focus on "Tight Q1 task"
    And 20 minutes of focus elapse
    And I complete the focused task directly from Focus
    Then the Pomodoro phase should be ready
    And task "Tight Q1 task" should have 20 recorded actual minutes
    And task "Tight Q1 task" should not appear in the active ranked plan
    And task "Calm Q2 follow-up" should be ranked Next #1
    And the active focus task should be "Calm Q2 follow-up"
    And no planning task should be inspected

  Scenario: Launching focus on a different task mid-session logs the interrupted session and switches cleanly
    Given an empty planning workspace at reference time
    When I add an important task "Task Alpha" due in 16 hours with manual duration 100 minutes
    And I add an important task "Task Beta" due in 48 hours with manual duration 50 minutes
    And I launch focus on "Task Alpha"
    And 10 minutes of focus elapse
    And I launch focus on "Task Beta"
    Then the Pomodoro phase should be focusing
    And the active focus session should be bound to "Task Beta"
    And task "Task Alpha" should have 10 recorded actual minutes

  Scenario: The default countdown ends exactly at the planned time and starts a break
    Given an empty planning workspace at reference time
    When I add an important task "Write release notes" with no deadline
    And I launch focus on "Write release notes"
    And 27 minutes of focus elapse
    Then the Pomodoro phase should be breakTime
    And task "Write release notes" should have 25 recorded actual minutes
    And the displayed timer text should be "03:00"
    When 3 minutes of focus elapse
    Then the Pomodoro phase should be breakOver
    When I start the next focus block
    Then the active focus session should be bound to "Write release notes"
    And the displayed timer text should be "25:00"

  Scenario: A block that ends offscreen counts as soon as the timer shows Break over
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 2 minutes of break
    When I add a daily all-day task "Algorithm" due today
    And I open the timer from the "Algorithm" row
    And I start the next focus block
    And 4 minutes of focus elapse
    And I start the next focus block
    And 4 minutes pass without timer reconciliation
    Then the timer should show Break over
    And task "Algorithm" should show 2 completed blocks in Tasks and the Live Activity
    When I reconcile the timer on return to the foreground
    Then task "Algorithm" should show 2 completed blocks in Tasks and the Live Activity
    And task "Algorithm" should have 4 recorded actual minutes

  Scenario: A relaunch records the block that finished while the app was gone
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 2 minutes of break
    When I add a daily all-day task "Algorithm" due today
    And I open the timer from the "Algorithm" row
    And I start the next focus block
    And 4 minutes of focus elapse
    And I start the next focus block
    And 4 minutes pass without timer reconciliation
    And I reload the Pomodoro engine from storage
    And I reconcile the timer on return to the foreground
    Then the timer should show Break over
    And task "Algorithm" should show 2 completed blocks in Tasks and the Live Activity
    And task "Algorithm" should have 4 recorded actual minutes

  Scenario: Break over stays for ten minutes and then the timer goes away
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 2 minutes of break
    When I add an important task "Write release notes" with no deadline
    And I open the timer from the "Write release notes" row
    And I start the next focus block
    And 4 minutes of focus elapse
    And 9 minutes of focus elapse
    Then the timer should show Break over
    When 1 minutes of focus elapse
    Then the timer should be gone
    And task "Write release notes" should have 2 recorded actual minutes

  Scenario: The timer is gone when the app returns long after the break
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 2 minutes of break
    When I add an important task "Write release notes" with no deadline
    And I open the timer from the "Write release notes" row
    And I start the next focus block
    And 14 minutes pass without timer reconciliation
    Then the timer surfaces should show no timer
    When I reload the Pomodoro engine from storage
    Then the timer should be gone
    And task "Write release notes" should have 2 recorded actual minutes
