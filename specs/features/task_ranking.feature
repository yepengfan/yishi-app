Feature: The first task is the right one
  The order never depends on the number a task gets from its id. That number only moves its dot on the radar.

  Scenario: With the same slack the more important task comes first
    Given an empty planning workspace at reference time
    When I add a ranking task "Tidy the notes" with importance 0.55 due in 3 hours that needs 60 minutes
    And I add a ranking task "Send the invoice" with importance 0.72 due in 3 hours that needs 60 minutes
    And I add a ranking task "Sign the contract" with importance 0.85 due in 3 hours that needs 60 minutes
    Then with any ids the order is "Sign the contract, Send the invoice, Tidy the notes"

  Scenario: Smaller slack comes before importance
    Given an empty planning workspace at reference time
    When I add a ranking task "Sign the contract" with importance 0.85 due in 3 hours that needs 30 minutes
    And I add a ranking task "Write the report" with importance 0.55 due in 3 hours that needs 90 minutes
    Then with any ids the order is "Write the report, Sign the contract"

  Scenario: With the same slack and importance the earlier due date comes first
    Given an empty planning workspace at reference time
    When I add a ranking task "Later" with importance 0.72 due in 3 hours that needs 60 minutes
    And I add a ranking task "Sooner" with importance 0.72 due in 2 hours that needs 30 minutes
    Then with any ids the order is "Sooner, Later"

  Scenario: The more important overdue task comes first
    Given an empty planning workspace at reference time
    When I add a ranking task "Big and late since today" with importance 0.55 due 1 hour ago that needs 600 minutes
    And I add a ranking task "Small and important" with importance 0.95 due 168 hours ago that needs 15 minutes
    Then with any ids the order is "Small and important, Big and late since today"

  Scenario: Overdue tasks of the same importance start with the longest delay
    Given an empty planning workspace at reference time
    When I add a ranking task "One hour late" with importance 0.72 due 1 hour ago that needs 600 minutes
    And I add a ranking task "Five days late" with importance 0.72 due 120 hours ago that needs 15 minutes
    Then with any ids the order is "Five days late, One hour late"

  Scenario: A task that used up its estimate still needs one focus block
    Given an empty planning workspace at reference time
    And focus is set to keep counting
    When I add an important task "Write the report" due in 8 hours with manual duration 120 minutes
    And I launch focus on "Write the report"
    And 150 minutes of focus elapse
    And I stop the active focus session
    Then task "Write the report" should have 25 minutes left
    And task "Write the report" should be in quadrant Q1
    And task "Write the report" should have slack status guardRail

  Scenario: One very long task does not make a new task long
    Given an empty planning workspace at reference time
    And 3 completed historical tasks with recorded durations 25, 30, and 600 minutes
    When I add an important task "New task" with no deadline
    Then task "New task" should have estimate source historicalBaseline of 50 minutes

  Scenario: Tasks timed for a moment do not make a new task short
    Given an empty planning workspace at reference time
    And 3 completed historical tasks with recorded durations 1, 2, and 4 minutes
    When I add an important task "New task" with no deadline
    Then task "New task" should have estimate source defaultPrior of 50 minutes
    And task "New task" should have baseline sample count 0

  Scenario: A repeating task counts once in the estimate
    Given an empty planning workspace at reference time
    And 5 completed historical tasks with recorded durations 120, 120, 120, 120, and 120 minutes
    And a daily task completed 30 times after 10 minutes of focus
    When I add an important task "New task" with no deadline
    Then task "New task" should have estimate source historicalBaseline of 120 minutes
    And task "New task" should have baseline sample count 6
