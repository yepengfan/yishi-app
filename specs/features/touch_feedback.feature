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

  Scenario: A change from a widget, a notification or another device gives no tap
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours
    And I launch focus on "Finalize the design"
    And 10 minutes of focus elapse
    And I stop the active focus session
    And another surface completes "Finalize the design"
    Then the iPhone has given 0 taps
