Feature: Future tasks in the Tasks tab
  Scenario: A timed one-off task stays on the radar and returns to the list at midnight
    Given an empty planning workspace at reference time
    When I add an important task "Send report" due in 36 hours
    Then Later should contain "Send report" only
    And task "Send report" should remain in the active ranked plan
    When the planning clock reaches the next UTC midnight
    Then Later should be empty
    And the main task list should contain "Send report" only

  Scenario: Completing a daily task puts the successor in Later and undo brings the current task back
    Given an empty planning workspace at reference time
    When I add a daily all-day task "Daily review" due today
    Then Later should be empty
    When I complete task "Daily review" from the Tasks list
    Then Later should contain "Daily review" only
    And the pending undo completion task should be "Daily review"
    When I use the task completion undo banner
    Then Later should be empty
    And the main task list should contain "Daily review" only
    And task "Daily review" should remain in the active ranked plan
