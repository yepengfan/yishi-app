Feature: Quick add
  Scenario: A title alone adds an important task without a date
    Given an empty planning workspace at reference time
    When I type "Write the review" in the small New Task sheet
    Then the sheet says "Goes to On track, about 50m" in English and "会放在从容，约 50分钟" in Chinese
    When I add the task from the small New Task sheet
    Then the main task list should contain "Write the review" only
    And task "Write the review" is important, has no date, no reminder and an automatic estimate

  Scenario: The place shows only after a title is typed
    Given an empty planning workspace at reference time
    When I type " " in the small New Task sheet
    Then the sheet says nothing about the place
    When I add the task from the small New Task sheet
    Then no task is added

  Scenario: A long task for today is urgent
    Given an empty planning workspace at reference time
    When I type "Send report" in the small New Task sheet
    And I choose today and an estimate of 480 minutes
    Then the sheet says "Goes to Today, Urgent, about 8h" in English and "会放在今天，紧急，约 8小时" in Chinese
    When I add the task from the small New Task sheet
    Then the new task is where the sheet said

  Scenario: A long task for tomorrow is urgent and goes to Later
    Given an empty planning workspace at reference time
    When I type "Send report" in the small New Task sheet
    And I choose tomorrow and an estimate of 480 minutes
    Then the sheet says "Goes to Later, Urgent, about 8h" in English and "会放在稍后，紧急，约 8小时" in Chinese
    When I add the task from the small New Task sheet
    Then the new task is where the sheet said

  Scenario: A task for next Monday goes to Later
    Given an empty planning workspace at reference time
    When I type "Send report" in the small New Task sheet
    And I choose next Monday and an estimate of 120 minutes
    Then the sheet says "Goes to Later, On track, about 2h" in English and "会放在稍后，从容，约 2小时" in Chinese
    When I add the task from the small New Task sheet
    Then the new task is where the sheet said
    And Later should contain "Send report" only

  Scenario: A time that has passed is overdue
    Given an empty planning workspace at reference time
    When I type "Send report" in the small New Task sheet
    And I choose a time one hour ago
    Then the sheet says "Goes to Today, Overdue, about 50m" in English and "会放在今天，已逾期，约 50分钟" in Chinese
    When I add the task from the small New Task sheet
    Then the new task is where the sheet said
