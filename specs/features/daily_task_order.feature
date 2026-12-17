Feature: Manual order for tasks due today
  Scenario: A manual order persists and newly due tasks append until automatic order is restored
    Given a task "First" due today estimated at 50 minutes
    And a task "Second" due yesterday estimated at 30 minutes
    When I set today's task order to "Second, First"
    And I reopen the focus store
    And I add a task "New" due today estimated at 75 minutes
    Then today's task order is "Second, First, New"
    And the widget's Today group is "Second, First, New"
    When I restore today's automatic task order
    Then today's task order is "New, First, Second"
    And the widget's Today group is "New, First, Second"
