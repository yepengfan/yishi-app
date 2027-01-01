Feature: macOS menu bar tasks
  Scenario: The menu follows the manual order of the Tasks Today section
    Given a menu with overdue, timed, all-day and later tasks
    When I set the Tasks Today order to "All day, Afternoon, Overdue, Morning"
    Then the menu lists "All day, Afternoon, Overdue, Morning" in order
    And the next card shows "All day"
    And the remaining menu rows are "Afternoon, Overdue, Morning"
    When I launch focus on "Afternoon"
    Then the remaining menu rows are "All day, Overdue, Morning"

  Scenario: A single ranked task leads the idle card and does not repeat in the list
    Given a menu with overdue, timed, all-day and later tasks
    Then the next card shows "Overdue"
    And the remaining menu rows follow Tasks Today without "Overdue"
    When I launch focus on "Morning"
    Then the next card shows no recommendation
    And the remaining menu rows follow Tasks Today without "Morning"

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
    And the displayed timer text should be "25:00"
    And task "Overdue" should have 1 recorded actual minutes

  Scenario: The status item counts down a break and shows zero at the end
    Given a menu with overdue, timed, all-day and later tasks
    When I launch focus on "Morning"
    And 25 minutes of focus elapse
    Then the menu status item displays "05:00"
    When 5 minutes of focus elapse
    Then the menu status item displays "00:00"
    When 10 minutes of focus elapse
    Then the menu status item hides the readout
    And the next card shows "Morning"

  Scenario: An early menu Stop records partial effort and returns to Next
    Given a menu with overdue, timed, all-day and later tasks
    When I launch focus on "Overdue"
    And 10 minutes of focus elapse
    And I press Stop in the menu card
    Then the next card shows "Overdue"
    And the menu status item hides the readout
    And the menu task "Overdue" shows a partial effort dot

  Scenario: The next card writes the time of a task as the Tasks page does
    Given a menu with overdue, timed, all-day and later tasks
    And I set the Tasks Today order to "Morning, Overdue, All day, Afternoon"
    Then the next card shows "Morning"
    And the next card writes "About 12m"
    When I launch focus on "Morning"
    And 10 minutes of focus elapse
    And I press Stop in the menu card
    Then the next card shows "Morning"
    And the next card shows only the effort dots

  Scenario: Completing a task in the menu can be undone
    Given a menu with overdue, timed, all-day and later tasks
    And I set the Tasks Today order to "Morning, Overdue, All day, Afternoon"
    When I mark "Morning" complete in the menu
    Then the menu lists "Overdue, All day, Afternoon" in order
    And the undo message reads "Completed “Morning”" in English
    When I use the task completion undo banner
    Then the menu lists "Morning, Overdue, All day, Afternoon" in order
