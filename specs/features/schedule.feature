Feature: Review a day on the Schedule page
  Scenario: Read recorded and in-progress focus without counting a break
    Given a Schedule day with an overrun session and a running timer
    Then Timed includes 45 minutes of focus
    And the day shows an overrun block and a running block
  Scenario: Review a future day with busy and free calendar events
    Given tomorrow has a 30-minute busy appointment and a free appointment
    Then tomorrow shows both events with 30 scheduled minutes and no focus
