Feature: Display-only focus Live Activity

  Scenario: Focus, overrun and break keep the activity linked to the same task
    Given an empty planning workspace at reference time
    And focus is set to keep counting
    When I add an important task "Review timer designs" with no deadline
    And I open the timer from the "Review timer designs" row
    And I start the next focus block
    Then the Live Activity should show a terracotta countdown for "Review timer designs"
    When 25 minutes of focus elapse
    Then the Live Activity should show a slate elapsed timer for "Review timer designs"
    When I log and start a break
    Then the Live Activity should show a slate countdown for "Review timer designs"
    When 5 minutes of focus elapse
    Then the Live Activity should show a slate finished break for "Review timer designs"

  Scenario: The same task remains available when a focus block ends automatically
    Given an empty planning workspace at reference time
    And the focus settings are 2 minutes of focus and 2 minutes of break
    When I add an important task "Edit the next chapter" with no deadline
    And I open the timer from the "Edit the next chapter" row
    And I start the next focus block
    Then the Live Activity should show a terracotta countdown for "Edit the next chapter"
    When 2 minutes of focus elapse
    Then the Live Activity should show a slate countdown for "Edit the next chapter"
    When 2 minutes of focus elapse
    Then the Live Activity should show a slate finished break for "Edit the next chapter"
