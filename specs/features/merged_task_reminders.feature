Feature: Same-minute task reminders
  Scenario: One device reminder lists same-minute tasks in Tasks order
    Given "Expenses" and "Database" have reminders in the same minute
    And "Tests" has a reminder in the following minute
    Then the device schedules 2 task reminders
    And the first reminder lists "Database" then "Expenses"

  Scenario: Task reminders are not Time Sensitive
    Given "Expenses" and "Database" have reminders in the same minute
    And "Tests" has a reminder in the following minute
    Then the device schedules 2 task reminders
    And no task reminder is Time Sensitive

  Scenario: Completing a task before delivery restores the single task reminder
    Given "Expenses" and "Database" have reminders in the same minute
    When I reconcile the pending task reminders
    And I complete the task "Database" before its reminder
    Then the device replaces the merged reminder with a single reminder for "Expenses"
