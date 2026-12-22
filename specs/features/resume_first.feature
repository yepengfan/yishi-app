Feature: Resume the most recently timed task today
  Scenario: An unfinished task moves forward after stopping
    Given a resume workspace with a calm task due today
    Then the resume priority list is "Primary, Continue"
    When I start timing "Continue" for resume
    Then the resume priority list is "Primary, Continue"
    When I pause the resume timer
    Then the resume priority list is "Primary, Continue"
    When I stop the resume timer
    Then the resume priority list is "Continue, Primary"
    And the resume Today group is "Continue, Primary"
    And the resume menu bar next task is "Continue"
    And every resume next marker shows "Continue"

  Scenario: Urgent tasks stay ahead of the most recently timed task
    Given a resume workspace with a calm task due today
    And an overdue resume task "Overdue"
    And a guard-rail resume task "Guard rail"
    When I start timing "Continue" for resume
    And I stop the resume timer
    Then the resume priority list is "Overdue, Guard rail, Continue, Primary"
    And the resume menu bar next task is "Overdue"
    And the resume menu bar remaining tasks are "Guard rail, Continue, Primary"
    And every resume next marker shows "Overdue"

  Scenario: Completing the most recently timed task returns the list to automatic order
    Given a resume workspace with a calm task due today
    When I start timing "Continue" for resume
    And I stop the resume timer
    And I complete the most recently timed resume task
    Then the resume priority list is "Primary"

  Scenario: The next day starts in automatic order
    Given a resume workspace with a calm task due today
    When I start timing "Continue" for resume
    And I stop the resume timer
    And the resume clock advances one day
    Then the resume priority list is "Primary, Continue"
    And the resume Today group is "Primary"

  Scenario: An undated task can become Next without creating a Today group
    Given a resume workspace without due dates
    When I start timing "Continue" for resume
    And I stop the resume timer
    Then the resume priority list is "Continue, Primary"
    And the resume Today group is empty
    And the resume menu bar next task is "Continue"
    And every resume next marker shows "Continue"

  Scenario: Restore automatic order brings back the resume rule
    Given a resume workspace with a calm task due today
    And a second calm resume task due today
    When I reorder the Today rows to "Second, Primary"
    And I start timing "Continue" for resume
    And I stop the resume timer
    Then the resume priority list is "Second, Primary, Continue"
    And the resume menu bar next task is "Second"
    And every resume next marker shows "Second"
    When I restore today's automatic task order
    Then the resume priority list is "Continue, Primary, Second"
    And every resume next marker shows "Continue"

  Scenario: A finished focus block promotes the task during its break
    Given a resume workspace with a calm task due today
    When I start timing "Continue" for resume
    And the resume focus block finishes
    Then the resume priority list is "Continue, Primary"
