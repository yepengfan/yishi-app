Feature: Manual order for tasks due today
  Drag a Today row by its body with the mouse on Mac.
  Touch and hold a Today row on iPhone to lift it in place while the other Today rows open a slot for it.

  Scenario: A manual order persists and newly due tasks append until automatic order is restored
    Given a task "First" due today estimated at 50 minutes
    And a task "Second" due yesterday estimated at 30 minutes
    When I reorder the Today rows to "Second, First"
    And I reopen the focus store
    And I add a task "New" due today estimated at 75 minutes
    Then today's task order is "Second, First, New"
    And the widget's Today group is "Second, First, New"
    When I restore today's automatic task order
    Then today's task order is "New, First, Second"
    And the widget's Today group is "New, First, Second"

  Scenario: A lifted row drops into the open slot and stays within Today
    Given a task "Long" due today estimated at 90 minutes
    And a task "Middle" due today estimated at 60 minutes
    And a task "Short" due today estimated at 30 minutes
    And an undated task "Someday"
    Then today's task order is "Long, Middle, Short"
    When I release "Short" in the slot before "Long"
    Then today's task order is "Short, Long, Middle"
    When I release "Short" at the end of Today
    Then today's task order is "Long, Middle, Short"
    When I release "Someday" in the slot before "Long"
    Then today's task order is "Long, Middle, Short"
    And the undated tasks are "Someday"
