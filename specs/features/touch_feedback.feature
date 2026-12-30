Feature: A light tap on iPhone when a task is completed and when a timer starts or stops

  Scenario: Completing a task, starting and stopping a timer in the app each give one tap
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours
    And I add a normal task "Read one chapter" with no deadline
    And I press start for "Finalize the design" in the app
    Then the iPhone has given 1 tap
    When 10 minutes of focus elapse
    And I press stop in the app
    Then the iPhone has given 2 taps
    When I press the circle of "Finalize the design" in the app
    Then the iPhone has given 3 taps

  Scenario: Switching to another timer or completing the running task gives one tap, not two
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours
    And I add a normal task "Read one chapter" with no deadline
    And I press start for "Finalize the design" in the app
    And I press start for "Read one chapter" in the app
    Then the iPhone has given 2 taps
    When I press the circle of "Read one chapter" in the app
    Then the iPhone has given 3 taps

  Scenario: Pausing, and a press that changes nothing, give no tap
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours
    And I press stop in the app
    Then the iPhone has given 0 taps
    When I press start for "Finalize the design" in the app
    And I press pause in the app
    Then the iPhone has given 1 tap

  Scenario: Restoring a task gives no tap, and Undo gives one because it completes the task again
    Given it is 2026-12-29 16:45
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    When I restore "Morning planning" on the Completed page
    Then the iPhone has given 0 taps
    When I press Undo after 1 second
    Then the iPhone has given 1 tap

  Scenario: Undo of a completion or a deletion gives no tap
    Given it is 2026-12-29 16:45
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    When I delete "Morning planning" on the Completed page
    And I press Undo after 1 second
    Then the iPhone has given 0 taps
    When I add a normal task "Read one chapter" with no deadline
    And I press the circle of "Read one chapter" in the app
    And I press Undo after 1 second
    Then the iPhone has given 1 tap

  Scenario: A change from a widget, a notification or another device gives no tap
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours
    And I launch focus on "Finalize the design"
    And 10 minutes of focus elapse
    And I stop the active focus session
    And another surface completes "Finalize the design"
    Then the iPhone has given 0 taps
