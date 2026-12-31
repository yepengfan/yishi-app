Feature: Private iCloud sync

  Scenario: First sync keeps work from both devices
    Given the phone has a local task named "Phone task"
    And the Mac has a local task named "Mac task"
    When the phone and Mac exchange their pending records
    Then both devices have exactly the tasks "Mac task" and "Phone task"

  Scenario: An offline deletion beats a later edit
    Given the phone has a local task named "Offline task"
    And the phone and Mac exchange their pending records
    When the phone deletes the task while offline
    And the Mac later renames the task to "Stale edit"
    And the phone and Mac exchange their pending records
    Then neither device has the task

  Scenario: Queue ordering and settled focus time follow the user
    Given the phone has a queue with "Read" ahead of "Write"
    When the phone moves the second item to the front and settles 90 seconds on it
    And the phone and Mac exchange their pending records
    Then both devices show "Write" before "Read" with 90 settled seconds on "Write"

  Scenario: A title edited on another device keeps the delivered reminder
    Given the phone delivered the reminder of a task named "Read the report"
    And the phone and Mac exchange their pending records
    When the Mac later renames the task to "Read the final report"
    And the phone and Mac exchange their pending records
    Then the phone keeps the delivered reminder
