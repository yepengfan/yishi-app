Feature: macOS menu bar tasks
  Scenario: Due tasks are listed by local day and time
    Given a menu with overdue, timed, all-day and later tasks
    Then the menu lists "Overdue, Morning, Afternoon, All day" in order

  Scenario: A single ranked task leads the idle card and does not repeat in the list
    Given a menu with overdue, timed, all-day and later tasks
    Then the next card shows "Overdue"
    And the remaining menu rows are "Morning, Afternoon, All day"
    When I launch focus on "Morning"
    Then the next card shows no recommendation
    And the remaining menu rows are "Overdue, Afternoon, All day"

  Scenario: Completing a recurring task removes the old occurrence and schedules the next one
    Given a daily task with notes "Send the report"
    Then the menu lists "Report" in order
    When I mark "Report" complete in the menu
    Then the menu has nothing due today
    And the next card shows no recommendation
    And the remaining menu rows are ""
    And the completed instance has no repeat rule and one successor is open
    And the successor is due tomorrow

  Scenario: Starting a different timer preserves the app's switch confirmation and default duration
    Given a menu with overdue, timed, all-day and later tasks
    When I launch focus on "Overdue"
    And 1 minutes of focus elapse
    Then starting "Morning" in the menu requires confirmation
    And the active focus session should be bound to "Overdue"
    When I confirm starting "Morning" in the menu
    Then the active focus session should be bound to "Morning"
    And the displayed timer text should be "12:00"
    And task "Overdue" should have 1 recorded actual minutes
