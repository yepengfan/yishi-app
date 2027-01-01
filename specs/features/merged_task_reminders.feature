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

  Scenario: The reminder of one task says when it is due
    Given "Expenses" is due today at 11:00
    Then a reminder of "Expenses" at 10:30 today says "Due today at 11:00" in English and "今天 11:00 截止" in Chinese
    And a reminder of "Expenses" at 10:30 yesterday says "Due tomorrow at 11:00" in English and "明天 11:00 截止" in Chinese
    And a reminder of "Expenses" at 0:05 tomorrow says "Due 1 Jan at 11:00" in English and "1月1日 11:00 截止" in Chinese

  Scenario: The reminder of an all-day task names only the day
    Given "Expenses" is due all day today
    Then a reminder of "Expenses" at 9:00 today says "Due today" in English and "今天截止" in Chinese
    And a reminder of "Expenses" at 9:00 yesterday says "Due tomorrow" in English and "明天截止" in Chinese

  Scenario: A reminder comes again ten minutes after the person asks for it
    Given the reminder of "Expenses" has just arrived
    When I ask for the reminder of "Expenses" again in 10 minutes
    Then the device reminds me of "Expenses" in 10 minutes
    When I wait 4 minutes for the reminder
    Then the device reminds me of "Expenses" in 6 minutes

  Scenario: Completing the task ends its postponed reminder
    Given the reminder of "Expenses" has just arrived
    When I ask for the reminder of "Expenses" again in 10 minutes
    And I complete the task "Expenses" before its reminder
    Then no reminder of "Expenses" comes in the next hour

  Scenario: Deleting the task ends its postponed reminder
    Given the reminder of "Expenses" has just arrived
    When I ask for the reminder of "Expenses" again in 10 minutes
    And I delete the task with the reminder "Expenses"
    Then no reminder of "Expenses" comes in the next hour

  Scenario: A new date ends the postponed reminder
    Given the reminder of "Expenses" has just arrived
    When I ask for the reminder of "Expenses" again in 10 minutes
    And "Expenses" is due next week instead
    Then no reminder of "Expenses" comes in the next hour

  Scenario: Turning the reminder off ends the postponed one
    Given the reminder of "Expenses" has just arrived
    When I ask for the reminder of "Expenses" again in 10 minutes
    And I turn off the reminder of "Expenses"
    Then no reminder of "Expenses" comes in the next hour

  Scenario: A postponed reminder joins the reminder of another task in the same minute
    Given the reminder of "Expenses" has just arrived
    And "Database" has a reminder in 10 minutes
    When I ask for the reminder of "Expenses" again in 10 minutes
    Then the device schedules 1 task reminders
    And the device reminds me of "Expenses" in 10 minutes
    When I complete the task "Database" before its reminder
    Then the device reminds me of "Expenses" in 10 minutes

  Scenario: A new title keeps the delivered reminder
    Given "Expenses" was reminded a minute ago
    When I rename the task "Expenses" to "Travel expenses"
    Then its delivered reminder stays
    When I move the deadline of "Travel expenses" to tomorrow
    Then its delivered reminder is removed
