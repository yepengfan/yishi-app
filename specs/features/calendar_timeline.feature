Feature: Calendar-aware timeline ribbon and loupe evaluation

  Scenario: Idle 25m focus fits before upcoming meeting and keeps readout hidden
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Product Architecture Review" starting in 35 minutes for 45 minutes
    When I evaluate the collapsed timeline window at Now for 25 minutes
    Then the loupe window should be free with 10 minutes buffer
    And the timeline readout capsule should be hidden

  Scenario: Switching to 45m surfaces conflict readout automatically while collapsed
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Product Architecture Review" starting in 35 minutes for 45 minutes
    When I evaluate the collapsed timeline window at Now for 45 minutes
    Then the loupe window should conflict with "Product Architecture Review" by 10 minutes
    And the timeline readout capsule should be visible

  Scenario: Expanding and inspecting far from Now stays expanded on release
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Afternoon Sync" starting in 120 minutes for 30 minutes
    When I evaluate the expanded timeline window at offset 110 minutes for 25 minutes
    Then the loupe window should conflict with "Afternoon Sync" by 15 minutes
    And the timeline readout capsule should be visible
    And releasing the ribbon at offset 110 minutes should stay expanded

  Scenario: Releasing near Now auto-collapses smoothly back to the idle bar
    Given an empty calendar timeline workspace at reference time
    When I evaluate the expanded timeline window at offset 2 minutes for 25 minutes
    Then releasing the ribbon at offset 2 minutes should auto-collapse

  Scenario: Scrubbing into the past surfaces recorded Pomodoro session before past events
    Given an empty calendar timeline workspace at reference time
    And a completed Pomodoro session "DynamoDB single-table modeling" starting 90 minutes ago for 25 minutes
    And a busy Apple calendar event "Morning Standup" starting 90 minutes ago for 25 minutes
    When I evaluate the expanded timeline window at offset -90 minutes for 25 minutes
    Then the loupe window should match past session "DynamoDB single-table modeling"

  Scenario: Hiding a calendar persists across reload and removes its conflict live
    Given an empty calendar timeline workspace at reference time
    And a busy calendar event "Holiday Reminder" in calendar "cal-holidays" starting in 10 minutes for 30 minutes
    When I hide calendar "cal-holidays" and reload from store
    And I evaluate the collapsed timeline window at Now for 25 minutes
    Then the loupe window should be free with no upcoming meeting
    And calendar "cal-holidays" should remain hidden

  Scenario: All-day free and declined events do not block focus windows
    Given an empty calendar timeline workspace at reference time
    And an all-day calendar event "Architecture Sprint Week"
    And a free calendar event "Optional Office Hours" starting in 10 minutes for 30 minutes
    And a declined calendar event "Skipped Vendor Call" starting in 10 minutes for 30 minutes
    When I evaluate the collapsed timeline window at Now for 25 minutes
    Then the loupe window should be free with no upcoming meeting

  Scenario: Multi-provider aggregator deduplicates identical events across providers
    Given an empty calendar timeline workspace at reference time
    And a synced calendar event "Design Critique" with external UID "uid-design-1" starting in 60 minutes for 45 minutes in account "iCloud"
    And a synced calendar event "Design Critique" with external UID "uid-design-1" starting in 60 minutes for 45 minutes in account "Google"
    And a synced calendar event "1:1 Sync" without external UID starting in 150 minutes for 30 minutes in account "iCloud"
    And a synced calendar event "  1:1 sync  " without external UID starting in 150 minutes for 30 minutes in account "Google"
    When I aggregate calendar events across providers
    Then there should be 2 unique calendar events
