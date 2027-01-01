Feature: Recurring tasks and notes

  Scenario: Completing a recurring task advances the series and undo restores the original
    Given a daily task with notes "Bring the agenda"
    When I complete the original recurring task
    Then the completed instance has no repeat rule and one successor is open
    When I undo the recurring completion
    Then the original recurring task is the only open instance

  Scenario: Notes survive reload and carry to the successor
    Given a daily task with notes "Bring the agenda"
    When I reload the recurring task store
    And I complete the original recurring task
    Then the open successor has notes "Bring the agenda"

  Scenario: Restoring from Completed leaves the series alone
    Given a daily task with notes "Bring the agenda"
    When I complete the original recurring task
    And I restore the original recurring task from Completed
    Then the restored original is standalone and the successor still repeats

  Scenario: Completing an overdue all-day task skips missed occurrences
    Given a daily task with notes "Bring the agenda"
    When three days pass without completing the recurring task
    And I complete the original recurring task
    Then the completed instance has no repeat rule and one successor is open
    And the successor is due tomorrow

  Scenario: Deleting the open occurrence ends the series
    Given a daily task with notes "Bring the agenda"
    When I complete the original recurring task
    And I delete the open successor
    Then the original remains in Completed and no successor is open

  Scenario: The form shows the time of earlier occurrences only when there is some
    Given a daily task whose occurrences took 20, 0 and 15 minutes
    Then the form shows "20, 0, 15" as its previous occurrences
    Given a daily task whose occurrences took 0, 0 and 0 minutes
    Then the form shows "" as its previous occurrences

  Scenario: A daily task is due every day after a move west
    Given a daily all-day task made in "Australia/Brisbane" by a person who is now in "Asia/Shanghai"
    Then completing it at 22:00 on ten days in a row leaves no day without it
