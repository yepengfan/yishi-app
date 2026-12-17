Feature: Focus settings

  Scenario: The timer opens at the default length regardless of the task estimate
    Given an empty planning workspace at reference time
    When I add an important task "Read documentation" due in 16 hours with manual duration 40 minutes
    And I open the timer from the "Read documentation" row
    Then the displayed timer text should be "25:00"

  Scenario: An edit during focus applies when the next block starts
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 3 minutes of break
    When I add an important task "Staged work" with no deadline
    And I open the timer from the "Staged work" row
    And I start the next focus block
    And the focus settings are 4 minutes of focus and 2 minutes of break
    And 2 minutes of focus elapse
    Then the Pomodoro phase should be breakTime
    And the displayed timer text should be "03:00"
    When 3 minutes of focus elapse
    And I start the next focus block
    Then the displayed timer text should be "04:00"

  Scenario: The timer uses the rest accent until the next focus block starts
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 3 minutes of break
    When I add an important task "Read documentation" with no deadline
    And I open the timer from the "Read documentation" row
    Then the timer accent should be terracotta
    When I start the next focus block
    Then the timer accent should be terracotta
    When 2 minutes of focus elapse
    Then the Pomodoro phase should be breakTime
    And the timer accent should be slate
    When 3 minutes of focus elapse
    Then the Pomodoro phase should be breakOver
    And the timer accent should be slate
    When I start the next focus block
    Then the Pomodoro phase should be focusing
    And the timer accent should be terracotta
