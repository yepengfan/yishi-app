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

  Scenario: The most recently timed task comes before urgent tasks
    Given a resume workspace with a calm task due today
    And an overdue resume task "Overdue"
    And a guard-rail resume task "Guard rail"
    When I start timing "Continue" for resume
    And I stop the resume timer
    Then the resume priority list is "Continue, Overdue, Primary, Guard rail"
    And the resume menu bar next task is "Continue"
    And the resume menu bar remaining tasks are "Overdue, Primary, Guard rail"
    And every resume next marker shows "Continue"

  Scenario: An urgent task moves first after a finished focus block and stays there
    Given a resume workspace with three urgent tasks due today
    Then the resume priority list is "Report, Slides, Practice"
    When I start timing "Practice" for resume
    Then the resume priority list is "Report, Slides, Practice"
    When the resume focus block finishes
    Then the resume priority list is "Practice, Report, Slides"
    When the resume break ends
    Then the resume priority list is "Practice, Report, Slides"
    When I start timing "Practice" for resume
    Then the resume priority list is "Practice, Report, Slides"
    When the resume focus block finishes
    Then the resume priority list is "Practice, Report, Slides"
    When I start timing "Practice" for resume
    And I stop the resume timer
    Then the resume priority list is "Practice, Report, Slides"
    And the resume menu bar remaining tasks are "Report, Slides"
    And every resume next marker shows "Practice"

  Scenario: The most recently timed task stays first when it is no longer urgent
    Given a resume workspace with three urgent tasks due today
    When I start timing "Practice" for resume
    And I stop the resume timer
    And the work left on "Practice" drops until it is not urgent
    Then the resume priority list is "Practice, Report, Slides"
    And every resume next marker shows "Practice"

  Scenario: Timing a second task moves that one first
    Given a resume workspace with three urgent tasks due today
    When I start timing "Practice" for resume
    And I stop the resume timer
    And I start timing "Slides" for resume
    Then the resume priority list is "Practice, Report, Slides"
    When I stop the resume timer
    Then the resume priority list is "Slides, Report, Practice"
    And every resume next marker shows "Slides"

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

  Scenario: A block of a few seconds changes nothing
    Given a resume workspace with a calm task due today
    When I work 2 seconds on "Continue" for resume
    Then the resume priority list is "Primary, Continue"
    And every resume next marker shows "Primary"

  Scenario: The blocks of one visit count together
    Given a resume workspace with a calm task due today
    When I work 30 seconds on "Continue" for resume
    Then the resume priority list is "Primary, Continue"
    When I work 30 seconds on "Continue" for resume
    Then the resume priority list is "Continue, Primary"
    And every resume next marker shows "Continue"

  Scenario: A short block on another task keeps the last real one first
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And I work 2 seconds on "Slides" for resume
    Then the resume priority list is "Practice, Report, Slides"
    And every resume next marker shows "Practice"
