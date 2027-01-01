Feature: Resume the most recently timed task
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

  Scenario: Completing or deleting the last task brings the one before it first
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And I work 60 seconds on "Slides" for resume
    Then the resume priority list is "Slides, Report, Practice"
    When I complete "Slides" for resume
    Then the resume priority list is "Practice, Report"
    And every resume next marker shows "Practice"
    When I undo that completion for resume
    Then the resume priority list is "Slides, Report, Practice"
    And every resume next marker shows "Slides"
    When I delete "Slides" for resume
    Then the resume priority list is "Practice, Report"
    And every resume next marker shows "Practice"

  Scenario: Automatic order returns once everything of the last work day is completed
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And I work 60 seconds on "Slides" for resume
    And I complete "Practice" for resume
    And I complete "Slides" for resume
    And an overdue resume task "Overdue"
    Then the resume priority list is "Overdue, Report"
    And every resume next marker shows "Overdue"

  Scenario: The task before the last one is still found on the next day
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And I work 60 seconds on "Slides" for resume
    And the resume clock advances one day
    Then the resume priority list is "Slides, Report, Practice"
    When I complete "Slides" for resume
    Then the resume priority list is "Practice, Report"
    And every resume next marker shows "Practice"

  Scenario: Only the last work day counts
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And the resume clock advances one day
    And I work 60 seconds on "Slides" for resume
    And the resume clock advances one day
    Then the resume priority list is "Slides, Report, Practice"
    When I complete "Slides" for resume
    Then the resume priority list is "Report, Practice"
    And every resume next marker shows "Report"

  Scenario: A task for a later day stays in Later until its day
    Given a resume workspace with three urgent tasks due today
    And a resume task "Ahead" due in 2 days
    When I work 60 seconds on "Practice" for resume
    And I work 60 seconds on "Ahead" for resume
    Then the resume priority list is "Practice, Report, Slides"
    And every resume next marker shows "Practice"
    And a widget loaded now shows "Practice" first after 1 midnight
    And a widget loaded now shows "Ahead" first after 2 midnights
    When the resume clock advances 2 days
    Then every resume next marker shows "Ahead"

  Scenario: Moving the last task to tomorrow brings the one before it first
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And I work 60 seconds on "Slides" for resume
    And I move "Slides" to tomorrow for resume
    Then the resume priority list is "Practice, Report"
    And every resume next marker shows "Practice"
    When the resume clock advances one day
    Then the resume priority list is "Slides, Report, Practice"

  Scenario: An order set by hand today also wins after a completion
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And I work 60 seconds on "Slides" for resume
    And I reorder the Today rows to "Report, Practice, Slides"
    And I complete "Slides" for resume
    Then the resume priority list is "Report, Practice"
    And every resume next marker shows "Report"

  Scenario: The most recently timed task stays first on the next days
    Given a resume workspace with a calm task due today
    When I start timing "Continue" for resume
    And I stop the resume timer
    Then a widget loaded now shows "Continue" first after 1 midnight
    When the resume clock advances one day
    Then the resume priority list is "Continue, Primary"
    And the resume Today group is "Continue, Primary"
    And every resume next marker shows "Continue"
    When the resume clock advances 7 days
    Then the resume priority list is "Continue, Primary"
    And every resume next marker shows "Continue"
    And every time zone shows "Continue" first

  Scenario: A task that became overdue stays first on the next day
    Given a resume workspace with three urgent tasks due today
    When I start timing "Practice" for resume
    And I stop the resume timer
    And the resume clock advances one day
    Then the resume priority list is "Practice, Report, Slides"
    And every resume next marker shows "Practice"

  Scenario: Undated tasks keep the most recently timed one first on the next day
    Given a resume workspace without due dates
    When I start timing "Continue" for resume
    And I stop the resume timer
    And the resume clock advances one day
    Then the resume priority list is "Continue, Primary"
    And the resume Today group is empty
    And every resume next marker shows "Continue"

  Scenario: On the next day only a visit of at least one minute takes the first place
    Given a resume workspace with three urgent tasks due today
    When I work 60 seconds on "Practice" for resume
    And the resume clock advances one day
    And I work 59 seconds on "Slides" for resume
    Then the resume priority list is "Practice, Report, Slides"
    When I start timing "Report" for resume
    Then the resume priority list is "Practice, Report, Slides"
    When I stop the resume timer
    Then the resume priority list is "Report, Slides, Practice"

  Scenario: Completing a repeating task brings the one before it first, and not its next date
    Given a resume workspace with a calm task due today
    And a daily resume task "Repeat" due today
    When I work 60 seconds on "Continue" for resume
    And I work 60 seconds on "Repeat" for resume
    Then every resume next marker shows "Repeat"
    When I complete "Repeat" for resume
    Then the resume priority list is "Continue, Primary"
    And every resume next marker shows "Continue"
    When the resume clock advances one day
    Then the resume priority list is "Continue, Primary, Repeat"

  Scenario: An order set by hand counts for its own day only
    Given a resume workspace with a calm task due today
    And a second calm resume task due today
    When I start timing "Continue" for resume
    And I stop the resume timer
    And I reorder the Today rows to "Second, Primary"
    Then the resume priority list is "Second, Primary, Continue"
    When the resume clock advances one day
    Then the resume priority list is "Continue, Primary, Second"
    When I reorder the Today rows to "Second, Primary"
    Then the resume priority list is "Second, Primary, Continue"
    When I restore today's automatic task order
    Then the resume priority list is "Continue, Primary, Second"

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
