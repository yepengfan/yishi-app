Feature: Task widgets
  Scenario: Widgets show the app's next task and group the full plan by quadrant
    Given widget tasks with different priority, due dates and quadrants
    Then the widget follows the current Tasks order
    And the widget keeps the radar's quadrant membership and counts
    And the widget groups overdue and undated tasks in the main list and tomorrow's task under Later

  Scenario: The quadrant widget counts the two sides with the words of the radar
    Given widget tasks with different priority, due dates and quadrants
    Then the quadrant widget says "Urgent 1" and "On track 2" in English and "紧急 1" and "从容 2" in Chinese
    And both numbers are the same as below the radar

  Scenario: Completing from a widget updates the completed list and the daily gauge
    Given a task due today in the widget
    When I complete that task from the widget
    Then the task is in the saved completed list
    And the widget is empty with one of one tasks done today

  Scenario: Starting a widget task uses the menu bar timer and prevents a second start
    Given a task due today in the widget
    When I start that task from the widget
    Then the widget shows the running task and hides play
    When I complete that task from the widget
    Then the widget stops focusing and the saved history contains the focus block

  Scenario: The widgets refresh for app changes and civil time boundaries
    Given a task due today in the widget
    Then the widget refreshes at its timed deadline and at midnight
    When I rename the task in the app
    Then the widget publishes the changed title

  Scenario: An interrupted focus block appears as a partial effort dot
    Given a task due today in the widget
    When I start that task from the widget
    And I interrupt the widget task's timer after ten minutes
    Then the widget shows the ten minutes as a partial effort dot

  Scenario: A widget checklist needs a separate tap after the final step
    Given a widget task with one unchecked step
    When I tap the displayed widget step
    Then the widget shows the checklist is done and the task is still open
    When I complete that task from the widget
    Then the task is in the saved completed list

  Scenario: A repeating task shows its next date only after the finished one has left
    Given a daily task in the widget
    When I complete that task from the widget
    Then for 3 seconds the widget shows only the finished task
    And after 3 seconds the widget shows its next date
    When I tap the finished task in the widget again
    Then the widget shows the daily task once, open and still repeating
