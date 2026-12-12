Feature: Task-first timers and reminders
  Scenario: Opening and collapsing a timer records nothing until Play
    Given a task named "Report" with 80 estimated minutes and 28 minutes already recorded
    When I open the timer from the "Report" row
    Then the dial shows 25 minutes and has not started
    When I collapse the unstarted timer
    Then there is no timer draft or active session and only the earlier session is recorded

  Scenario: Switching away from a paused session needs confirmation
    Given a task named "Report" with 80 estimated minutes and 28 minutes already recorded
    And a task named "Inbox" with no estimate
    When I open the timer from the "Report" row
    And I start and pause the timer after 15 seconds
    And I request the timer for "Inbox"
    Then switching requires confirmation and "Report" stays paused
    When I confirm the switch to "Inbox"
    Then the dial shows 25 minutes and has not started
    And the last session has 15 recorded seconds

  Scenario: Completing a task removes its reminder and undo restores the same identifier
    Given an open task with an all-day reminder for tomorrow
    When I complete the task with the reminder
    Then the device cancels its pending reminder
    When I restore the task with the reminder
    Then the device schedules the original reminder again

  Scenario: All-day and reminder fields travel in the same task record
    Given the phone has a local task named "Report"
    When the phone sets an all-day due date and day-before reminder
    And the phone and Mac exchange their pending records
    Then the Mac has the all-day due date and day-before reminder on "Report"
