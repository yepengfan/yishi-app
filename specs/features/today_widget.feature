Feature: Today widget
  The widget shows the day's focus sessions on a time strip and the Today tasks.

  Scenario: The time strip matches the Schedule page
    Given a day with a completed session, an early stop and an overtime session
    Then the Today widget shows the same blocks and spent time as the Schedule page
    And the Today widget counts 2 completed focus sessions
    And the overtime block turns slate blue after its planned end

  Scenario: An early session extends the time strip
    Given a focus session at 4:40 today
    Then the time strip runs from hour 4 to 24
    When the widget's day has no session before 6:00
    Then the time strip runs from hour 6 to 24

  Scenario: The running session is outlined and hides every play button
    Given a task due today in the widget
    When I start that task from the widget
    And ten minutes pass in the Today widget
    Then the time strip outlines one ten-minute running block
    And the Today widget marks that task in progress and offers no play button

  Scenario: Today tasks keep the Tasks page order with finished tasks last
    Given three tasks due today in a manual order
    When I complete the first Today task from the widget
    Then the Today widget lists the other two in order and the finished task last
    And the Today widget shows 1 of 3 tasks done

  Scenario: The widget rolls over at midnight
    Given a day with a completed session, an early stop and an overtime session
    And three tasks due today in a manual order
    When I complete the first Today task from the widget
    Then the Today widget is scheduled to refresh at midnight
    And after midnight it has no sessions and no finished tasks

  Scenario: A session across midnight counts once
    Given a timer that starts 10 minutes before midnight and completes after 25 minutes
    Then the Today widget counted 0 focus sessions and 10 minutes on the day it started
    And the Today widget counts 1 focus session and 15 minutes on the day it ended

  Scenario: A day without sessions or tasks
    Then the Today widget has no sessions and no tasks
