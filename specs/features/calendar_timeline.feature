Feature: Zero-modal timeline ribbon, frameless ghost block, and rotating Focus dial

  Scenario: Return to Now splits and merges only after the ribbon settles
    Given an empty calendar timeline workspace at reference time
    When I evaluate the timeline window at Now for 25 minutes
    And the ribbon is settled
    Then the ribbon control should remain hidden
    When I scroll the timeline to offset 20 minutes for 25 minutes
    And the ribbon is moving
    Then the ribbon control should remain hidden
    When the ribbon is settled
    Then the ribbon control should remain visible
    When I evaluate the timeline window at Now for 25 minutes
    And the ribbon is moving
    Then the ribbon control should remain visible
    When the ribbon is settled
    Then the ribbon control should remain hidden

  Scenario: Resting at Now with 25m focus fits before upcoming meeting and leaves the dial info line empty
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Product Architecture Review" starting in 35 minutes for 45 minutes
    When I evaluate the timeline window at Now for 25 minutes
    Then the loupe window should be free with 10 minutes buffer
    And the dial info line should be empty
    And the return to Now button should be hidden
    And the ghost block should have 0 conflict overlap slices

  Scenario: Switching to 45m surfaces the conflict info line and exact overlap slice while resting at Now
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Product Architecture Review" starting in 35 minutes for 45 minutes
    When I evaluate the timeline window at Now for 45 minutes
    Then the loupe window should conflict with "Product Architecture Review" by 10 minutes
    And the dial info line should say "Meeting conflict · Product Architecture Review"
    And the return to Now button should be hidden
    And the ghost block should have 1 conflict overlap slice totaling 10 minutes

  Scenario: The dial offers to end the timer before the first meeting in the way
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Standup" starting in 11 minutes for 5 minutes
    And a busy Google calendar event "Product Architecture Review" starting in 20 minutes for 45 minutes
    When I evaluate the timeline window at Now for 45 minutes
    Then the dial info line should say "Meeting conflict · Product Architecture Review"
    And the dial should offer to shorten the timer to 11 minutes
    When I shorten the timer as the dial offers
    Then the timer should be set to 11 minutes
    And the dial should not offer to shorten the timer
    And the ghost block should have 0 conflict overlap slices

  Scenario: The dial has no shorter length to offer while a meeting is running
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Standup" starting in -5 minutes for 15 minutes
    When I evaluate the timeline window at Now for 25 minutes
    Then the dial info line should say "Meeting conflict · Standup"
    And the dial should not offer to shorten the timer

  Scenario: Scrolling away from Now shows the inspected conflict and a return button
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Afternoon Sync" starting in 120 minutes for 30 minutes
    When I scroll the timeline to offset 110 minutes for 25 minutes
    Then the loupe window should conflict with "Afternoon Sync" by 15 minutes
    And the dial info line should say "Meeting conflict · Afternoon Sync"
    And the return to Now button should be visible
    And offset 110 minutes should not be anchored near Now

  Scenario: Scrolling near Now remains anchored at Now and leaves the dial info line empty when clear
    Given an empty calendar timeline workspace at reference time
    When I scroll the timeline to offset 2 minutes for 25 minutes
    Then offset 2 minutes should be anchored near Now
    And the dial info line should be empty
    And the return to Now button should be hidden

  Scenario: A clear inspection away from Now shows only the time range
    Given an empty calendar timeline workspace at reference time
    When I scroll the timeline to offset 20 minutes for 25 minutes
    Then the dial info line should show the interval from 05:40 to 06:05
    And the return to Now button should be visible

  Scenario: Scrubbing into the past surfaces recorded Pomodoro session before past events
    Given an empty calendar timeline workspace at reference time
    And a completed Pomodoro session "DynamoDB single-table modeling" starting 90 minutes ago for 25 minutes
    And a busy Apple calendar event "Morning Standup" starting 90 minutes ago for 25 minutes
    When I scroll the timeline to offset -90 minutes for 25 minutes
    Then the loupe window should match past session "DynamoDB single-table modeling"
    And the dial info line should show the interval from 03:50 to 04:15
    And the return to Now button should be visible

  Scenario: Hiding a calendar persists across reload and removes its conflict live
    Given an empty calendar timeline workspace at reference time
    And a busy calendar event "Holiday Reminder" in calendar "cal-holidays" starting in 10 minutes for 30 minutes
    When I hide calendar "cal-holidays" and reload from store
    And I evaluate the timeline window at Now for 25 minutes
    Then the loupe window should be free with no upcoming meeting
    And calendar "cal-holidays" should remain hidden

  Scenario: A daily event remains visible when the calendar fetch includes yesterday's occurrence
    Given an empty calendar timeline workspace at reference time
    And a daily Apple calendar event "Reading" starting in 820 minutes for 120 minutes
    When I scroll the timeline to offset 825 minutes for 25 minutes
    Then the ribbon can distinguish both occurrences of the recurring event
    And the ghost block should have 1 conflict overlap slice totaling 25 minutes

  Scenario: Timed free events appear on the ribbon without blocking focus windows
    Given an empty calendar timeline workspace at reference time
    And an all-day calendar event "Architecture Sprint Week"
    And a free calendar event "Optional Office Hours" starting in 10 minutes for 30 minutes
    And a declined calendar event "Skipped Vendor Call" starting in 10 minutes for 30 minutes
    When I evaluate the timeline window at Now for 25 minutes
    Then the loupe window should be free with no upcoming meeting
    And the ribbon should show only "Optional Office Hours"
    And the ghost block should have 0 conflict overlap slices

  Scenario: Multi-provider aggregator deduplicates identical events across providers
    Given an empty calendar timeline workspace at reference time
    And a synced calendar event "Design Critique" with external UID "uid-design-1" starting in 60 minutes for 45 minutes in account "iCloud"
    And a synced calendar event "Design Critique" with external UID "uid-design-1" starting in 60 minutes for 45 minutes in account "Google"
    And a synced calendar event "1:1 Sync" without external UID starting in 150 minutes for 30 minutes in account "iCloud"
    And a synced calendar event "  1:1 sync  " without external UID starting in 150 minutes for 30 minutes in account "Google"
    When I aggregate calendar events across providers
    Then there should be 2 unique calendar events

  Scenario: Turning the dial snaps to a meeting start while its hatched arc stays still
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Product Architecture Review" starting in 35 minutes for 45 minutes
    When I drag the focus dial to 34 minutes
    Then the dial should snap to 35 minutes at the meeting boundary
    And the dial should draw a meeting arc from angle -360 to -210
    And the dial info line should be empty
    And the ghost block should have 0 conflict overlap slices

  Scenario: Turning the dial past a meeting boundary hatches only the ghost block overlap
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Product Architecture Review" starting in 35 minutes for 45 minutes
    When I drag the focus dial to 45 minutes
    Then the dial should settle at 45 minutes without boundary snap
    And the dial should draw a meeting arc from angle -360 to -210
    And the dial info line should say "Meeting conflict · Product Architecture Review"
    And the ghost block should have 1 conflict overlap slice totaling 10 minutes

  Scenario: The inspected meeting end is a snap target
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Review" starting in 30 minutes for 10 minutes
    When I scroll the timeline to offset 20 minutes for 25 minutes
    And I drag the focus dial to 21 minutes
    Then the dial should snap to 20 minutes at the meeting boundary
    And the dial should draw a meeting arc from angle -120 to -60
    And the ghost block should have 1 conflict overlap slice totaling 10 minutes

  Scenario: The running dial announces an imminent meeting, a meeting underway, and overrun
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Review" starting in 10 minutes for 45 minutes
    And focus is set to keep counting
    When I add an important task "Architecture" with no deadline
    And I launch focus on "Architecture"
    Then the running dial info line should say "Review in 10 minutes"
    When 10 minutes of focus elapse
    Then the running dial info line should say "Review in progress"
    When 16 minutes of focus elapse
    Then the running dial info line should say "Overrun"

  Scenario: An upcoming meeting stays aligned with the pointer after a pause
    Given an empty calendar timeline workspace at reference time
    And a busy Google calendar event "Review" starting in 20 minutes for 20 minutes
    When I add an important task "Architecture" with no deadline
    And I launch focus on "Architecture"
    And 5 minutes of focus elapse
    And I pause focus for 10 minutes and resume
    Then the running dial info line should say "Review in 5 minutes"
    And the meeting arc should begin 30 degrees counterclockwise from the index

  Scenario: Primary mouse drag follows the pointer then glides on release
    Given the macOS timeline is at 200 points in a 500-point scroll range
    When I drag the timeline by -80 points
    Then the timeline offset should be 280 points
    When I release with predicted translation -145 points
    Then the timeline offset should be 345 points

  Scenario: Primary mouse drag and glide respect the day edges
    Given the macOS timeline is at 490 points in a 500-point scroll range
    When I drag the timeline by -50 points
    Then the timeline offset should be 500 points
    When I drag the timeline by 450 points
    Then the timeline offset should be 0 points
    When I release with predicted translation 600 points
    Then the timeline offset should be 0 points

  Scenario: A mouse click is still available for time selection
    Given the macOS timeline is at 200 points in a 500-point scroll range
    When I move the mouse by 2 points before releasing
    Then the gesture should remain a click
