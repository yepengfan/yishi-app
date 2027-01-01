Feature: Today widget
  The widget shows the day's focus sessions on a time strip and the Today tasks. On the Lock Screen it
  shows the count, the total time and the same strip, straight or as a ring.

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

  Scenario: Today tasks keep the Tasks page order and a finished task leaves the list
    Given three tasks due today in a manual order
    When I complete the first Today task from the widget
    Then the Today widget lists only the other two in order
    And the Today widget shows 1 of 3 tasks done
    And the Today widget does not say all done

  Scenario: A finished task keeps its place for three seconds before it leaves
    Given three tasks due today in a manual order
    When I complete the first Today task from the widget
    Then for 3 seconds the Today widget shows "Third" as finished above "First" and "Second"
    And after 3 seconds the Today widget shows "First" and "Second"
    And the Today widget is scheduled to refresh after 3 seconds
    And the Today widget shows 1 of 3 tasks done

  Scenario: Several finished tasks leave together three seconds after the last tap
    Given three tasks due today in a manual order
    When I complete the first Today task from the widget
    And I complete the next Today task from the widget 2 seconds later
    Then for 3 seconds the Today widget shows "Third" and "First" as finished above "Second"
    And after 3 seconds the Today widget shows only "Second"

  Scenario: A second tap takes the completion back
    Given three tasks due today in a manual order
    When I complete the first Today task from the widget
    And I tap the finished task in the widget again
    Then the Today widget shows "Third", "First" and "Second" with nothing finished

  Scenario: A tap that comes too late does not finish the task that moved up
    Given three tasks due today in a manual order
    When I complete the first Today task from the widget
    And I tap the same place right after the finished task has left
    Then the Today widget lists only the other two in order

  Scenario: The first task keeps its place when the one below it leaves
    Given three tasks due today in a manual order
    When I complete the second Today task from the widget
    And I tap the first task right after the finished task has left
    Then the Today widget shows "Third" as finished and "Second" as open

  Scenario: The last finished task stays for three seconds before the picture takes its place
    Given a task due today in the widget
    When I complete that task from the widget
    Then for 3 seconds the Today widget shows "Report" as finished
    And after 3 seconds the Today widget says all done

  Scenario: The last finished task gives the list's place to a picture that follows the clock
    Given a task due today in the widget
    When I complete that task from the widget
    And the finished task has left the widget
    Then from 0:00 to 4:59 the Today widget says all done with the night picture
    And from 5:00 to 11:59 the Today widget says all done with the morning picture
    And from 12:00 to 16:59 the Today widget says all done with the afternoon picture
    And from 17:00 to 20:59 the Today widget says all done with the evening picture
    And from 21:00 to 23:59 the Today widget says all done with the night picture
    And the Today widget is scheduled to refresh when the picture changes

  Scenario: A running timer takes the invitation to rest away
    Given a task due today in the widget
    And a task due tomorrow in the widget
    When I complete that task from the widget
    And the finished task has left the widget
    And I start the task due tomorrow from the widget
    Then the Today widget says all done without an invitation to rest
    When that timer stops
    Then the Today widget says all done with an invitation to rest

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
    And the Today widget does not say all done

  Scenario: Every session of a full day stays visible on the Lock Screen ring
    Given twelve focus sessions today with five-minute breaks
    Then the Lock Screen ring shows 12 separate bright segments
    And a thin mark on the Lock Screen ring shows the current time

  Scenario: The Lock Screen ring outlines the running block up to now
    Given a task due today in the widget
    When I start that task from the widget
    Then the Lock Screen ring shows an open outline that ends at the current time

  Scenario: The count is right when a session ends while the app sleeps
    Given a 25-minute timer with an automatic break started from the widget
    Then the Today widget is scheduled to refresh when that session ends
    And at that refresh it counts 1 focus session with nothing in progress
