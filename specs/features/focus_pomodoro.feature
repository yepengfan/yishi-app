Feature: Task-bound Pomodoro focus and flow overrun ground truth

  Scenario: Flow overrun continues uninterrupted without a plus sign prefix
    Given an empty planning workspace at reference time
    When I add an important task "Deep architecture review" with no deadline
    And I launch focus on "Deep architecture review"
    And 30 minutes of focus elapse
    Then the Pomodoro phase should be overrun
    And the displayed timer text should be "05:00"
    And the displayed timer text should not contain "+"

  Scenario: Completing a focus session logs ground-truth actual minutes onto the bound task
    Given an empty planning workspace at reference time
    When I add an important task "Implement slack math" with no deadline
    And I launch focus on "Implement slack math"
    And 28 minutes of focus elapse
    And I log and start a break
    Then the Pomodoro phase should be breakTime
    And task "Implement slack math" should have 28 recorded actual minutes
