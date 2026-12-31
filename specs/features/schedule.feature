Feature: Review a day on the Schedule page
  Calendar event details are read-only. The Calendar action opens the system app.

  Scenario: Read recorded and in-progress focus without counting a break
    Given a Schedule day with an overrun session and a running timer
    Then Timed includes 45 minutes of focus
    And the day shows an overrun block and a running block
  Scenario: A session across midnight counts once, on the day it ends
    Given a completed 25-minute session that started 10 minutes before midnight
    Then the day it started shows 10 minutes and a partial dot
    And the day it ended shows 15 minutes and a completed dot
  Scenario: Stopping a paused timer the next day leaves the block on its own day
    Given I focus for 20 minutes late in the evening and pause
    When I stop the timer the next morning
    Then the evening shows one 20-minute block with 20 minutes of focus
    And the next day shows no focus
  Scenario: Review a future day with busy and free calendar events
    Given tomorrow has a 30-minute busy appointment and a free appointment
    Then tomorrow shows both events with 30 scheduled minutes and no focus
  Scenario: Jump to a date, browse across months, and return to today
    When I choose December 31 in the Schedule date picker
    Then Schedule displays December 31
    When I move Schedule to the next day
    Then Schedule displays January 1
    When I move Schedule to the previous day
    Then Schedule displays December 31
    When I return Schedule to today
    Then Schedule displays today
  Scenario: Choosing Schedule again returns to today around now
    Given Schedule displays today
    When I choose Schedule again
    Then Schedule displays today
    And the timeline shows the hours around now
    When I move Schedule to the next day
    And I open Schedule from another page
    Then Schedule displays tomorrow
    And the timeline keeps the hours on screen
    When I choose Schedule again
    Then Schedule displays today
    And the timeline shows the hours around now
  Scenario: Changing the day keeps the hours on screen
    Given Schedule displays today
    When I move Schedule to the next day
    Then the timeline keeps the hours on screen
    When I move Schedule to the previous day
    Then the timeline keeps the hours on screen
    When I choose December 31 in the Schedule date picker
    Then the timeline keeps the hours on screen
    When I return Schedule to today
    Then the timeline shows the hours around now
  Scenario: Choosing Schedule again closes a replay
    Given Schedule displays today
    When I open the replay of yesterday from Schedule
    And I choose Schedule again
    Then the replay is closed
    And Schedule displays today
    And the timeline shows the hours around now
  Scenario: Every day has the same heading height
    Given a day with 4 calendar hours and 6 h 30 min of focus
    And a day with 6 h 30 min of calendar events and 6 h 3 min of focus
    And a day without records and a future day
    Then their Schedule headings have the same height on every iPhone width and on Mac
  Scenario: A 25-minute session that ended a second early shows its times
    Given a completed session of 24 minutes and 59 seconds
    Then its block on the timeline has room for the title and the time range
