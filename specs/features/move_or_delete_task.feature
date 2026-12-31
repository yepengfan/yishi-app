Feature: Move a task to tomorrow or today, or delete it, from its row

  Scenario: Tomorrow keeps the time of a task
    Given it is noon on 2026-12-16 and a task due "2026-12-16 15:00"
    When I move the task to tomorrow from its row
    Then the task is in Later, due "2026-12-17 15:00"

  Scenario: Tomorrow keeps an all-day task all-day
    Given it is noon on 2026-12-16 and a task due "2026-12-16"
    When I move the task to tomorrow from its row
    Then the task is in Later, due "2026-12-17"

  Scenario: Tomorrow gives a date to a task without one
    Given it is noon on 2026-12-16 and a task without a date
    When I move the task to tomorrow from its row
    Then the task is in Later, due "2026-12-17"

  Scenario: Tomorrow counts from today for an overdue task
    Given it is noon on 2026-12-16 and a task due "2026-12-13 09:30"
    When I move the task to tomorrow from its row
    Then the task is in Later, due "2026-12-17 09:30"

  Scenario: Today keeps the time, also when it has passed
    Given it is noon on 2026-12-16 and a task due "2026-12-20 09:00"
    When I move the task to today from its row
    Then the task is in Today, due "2026-12-16 09:00"

  Scenario: Undo puts a moved task back
    Given it is noon on 2026-12-16 and a task due "2026-12-16 15:00"
    When I move the task to tomorrow from its row
    And I undo the move after 3 seconds
    Then the task is in Today, due "2026-12-16 15:00"

  Scenario: A move is final after the undo time
    Given it is noon on 2026-12-16 and a task due "2026-12-16 15:00"
    When I move the task to tomorrow from its row
    And I undo the move after 4 seconds
    Then the task is in Later, due "2026-12-17 15:00"

  Scenario: A task keeps its date and stays while its timer runs
    Given it is noon on 2026-12-16 and a task due "2026-12-16 15:00"
    And the timer of the task runs
    When I move the task to tomorrow from its row
    And I delete the task from its row
    Then the task is in Today, due "2026-12-16 15:00"

  Scenario: Only this occurrence of a weekly task moves to tomorrow
    Given it is noon on 2026-12-16 and a weekly task due "2026-12-14 10:00"
    When I move the task to tomorrow from its row
    And I complete the moved task
    Then the next occurrence is due "2026-12-21 10:00"

  Scenario: An occurrence that is done early does not come again
    Given it is noon on 2026-12-16 and a weekly task due "2026-12-21 10:00"
    When I move the task to today from its row
    And I complete the moved task
    Then the next occurrence is due "2026-12-28 10:00"

  Scenario: Only this occurrence of a repeating task is deleted
    Given it is noon on 2026-12-16 and a weekly task due "2026-12-14 10:00"
    When I delete the task from its row
    Then the next occurrence is due "2026-12-21 10:00"
    When I undo the deletion from the row
    Then the task is in Today, due "2026-12-14 10:00"
