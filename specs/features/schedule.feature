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
  Scenario: The Today button transitions as the selected day crosses today
    Given Schedule displays today
    When I move Schedule to the next day
    Then the Today button appears with animation when motion is enabled
    When I move Schedule to the previous day
    Then the Today button disappears with animation when motion is enabled
    When I choose December 31 in the Schedule date picker
    Then the Today button appears with animation when motion is enabled
    When I return Schedule to today
    Then the Today button disappears with animation when motion is enabled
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
