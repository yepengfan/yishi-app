Feature: Task-first timers and reminders
  Scenario: Opening and collapsing a timer records nothing until Play
    Given a task named "Report" with 80 estimated minutes and 28 minutes already recorded
    When I open the timer from the "Report" row
    Then the dial shows 25 minutes and has not started
    When I turn the dial to 30 minutes
    Then the dial shows 30 minutes and has not started
    When I collapse the unstarted timer
    Then there is no timer draft or active session and only the earlier session is recorded
    When I open the timer from the "Report" row
    Then the dial shows 25 minutes and has not started

  # iOS does not begin to close the page when the first movement of a swipe is large.
  # testFastSwipeDownClosesTheTimer makes that swipe on the iPhone.
  Scenario: A fast swipe down closes the timer page like its button
    Given a task named "Report" with 80 estimated minutes and 28 minutes already recorded
    When I open the timer from the "Report" row
    And I swipe the timer page down 227 points at 1400 points per second
    Then the timer page closes
    And there is no timer draft or active session and only the earlier session is recorded
    When I open the timer from the "Report" row
    And I start the timer and collapse it after 120 seconds
    And I reopen it from the mini timer
    And I swipe the timer page down 40 points at 400 points per second
    Then the timer page stays open
    When I swipe the timer page down 227 points at 1400 points per second
    Then the timer page closes
    And the mini timer still shows 23 minutes left for "Report"

  Scenario: The mini timer stays available when the running timer collapses
    Given a task named "Algorithm" with no estimate
    When I open the timer from the "Algorithm" row
    Then the mini timer is unavailable
    When I start the timer and collapse it after 120 seconds
    Then the mini timer still shows 23 minutes left for "Algorithm"
    When I reopen it from the mini timer
    Then the mini timer still shows 23 minutes left for "Algorithm"

  Scenario: The compact timer ring counts down, freezes on pause, and empties after the break
    Given a task named "Algorithm" with no estimate
    When I open the timer from the "Algorithm" row
    And I start the timer and collapse it after 750 seconds
    Then the compact timer ring is 50 percent full and terracotta
    When I pause the compact timer for 30 seconds
    Then the compact timer ring is 50 percent full and terracotta
    And the compact timer ring is dimmed
    When I resume the compact timer and 900 seconds pass
    Then the compact timer ring is 50 percent full and slate
    When 150 timer seconds pass
    Then the compact timer ring is 0 percent full and slate
    And the compact timer ring breathes only with motion enabled

  Scenario: A running row says when its countdown is paused
    Given a task named "Algorithm" with no estimate
    When I open the timer from the "Algorithm" row
    And I start the timer and collapse it after 750 seconds
    Then the running row says "In progress" beside a countdown at full strength in light and dark
    And VoiceOver reads the row countdown as "12:30"
    When I pause the compact timer for 30 seconds
    Then the running row says "Paused" beside a countdown dimmed in light and at full strength in dark
    And VoiceOver reads the row countdown as "Paused. 12:30"
    When I resume the compact timer and 30 seconds pass
    Then the running row says "In progress" beside a countdown at full strength in light and dark
    And VoiceOver reads the row countdown as "12:00"

  Scenario: The running task stays in the first card after collapsing its timer
    Given I add a daily all-day task "Skill" due today
    When I open the timer from the "Skill" row
    And I start the timer and collapse it after 15 seconds
    Then the main task list should contain "Skill" only
    And the "Skill" card shows an active effort pip and stays at the top of the priority order
    And the mini timer still shows 25 minutes left for "Skill"

  Scenario: A later task keeps its place and shows progress while its timer is running
    Given a task named "Report" with 75 estimated minutes and 25 minutes already recorded
    And I add a daily all-day task "Inbox" due today
    Then the priority order remains "Inbox" then "Report"
    When I open the timer from the "Report" row
    And I start the timer and collapse it after 750 seconds
    Then the priority order remains "Inbox" then "Report"
    And the "Report" row shows a solid dot, a solid-stroke hollow in-progress dot, and a dashed dot
    When I complete "Report" from its row
    Then the priority order contains only "Inbox"

  Scenario: The iPhone tab bar can minimize on scroll while the mini timer is available
    Given a task named "Algorithm" with no estimate
    When I open the timer from the "Algorithm" row
    Then the mini timer is unavailable
    When I start the timer and collapse it after 30 seconds
    Then the mini timer still shows 25 minutes left for "Algorithm"
    When I stop the active timer
    Then the mini timer is unavailable

  Scenario: Switching away from a paused session needs confirmation
    Given a task named "Report" with 80 estimated minutes and 28 minutes already recorded
    And a task named "Inbox" with no estimate
    When I open the timer from the "Report" row
    And I start and pause the timer after 15 seconds
    And I request the timer for "Inbox"
    Then switching requires confirmation and "Report" stays paused
    And the switch question for "Inbox" says "This session is under a minute. It will be recorded too."
    When I confirm the switch to "Inbox"
    Then the active focus session should be bound to "Inbox"
    And the displayed timer text should be "25:00"
    And the last session has 15 recorded seconds

  Scenario: The switch question names the item and the minutes that will be recorded
    Given a task named "Report" with 80 estimated minutes and 28 minutes already recorded
    And a task named "Inbox" with no estimate
    When I open the timer from the "Report" row
    And I start and pause the timer after 725 seconds
    And I request the timer for "Inbox"
    Then the switch question for "Inbox" says "The 12 minutes of this session will be recorded."

  Scenario: Starting another task during a break opens its dial
    Given an empty planning workspace at reference time
    When I add an important task "Report" with no deadline
    And I add an important task "Inbox" with no deadline
    And I open the timer from the "Report" row
    And I start the next focus block
    And 26 minutes of focus elapse
    And I open the timer from the "Inbox" row
    Then the dial shows 25 minutes and has not started

  Scenario: Stopping a timer credits part of the block on the task row
    Given a task named "Report" with 75 estimated minutes and 25 minutes already recorded
    When I open the timer from the "Report" row
    And I start the timer and stop it after 600 seconds
    Then the "Report" row shows one solid dot, a 10-minute partial dot, and one dashed dot

  Scenario: Focus dots follow the order the blocks happened
    Given a task named "Report" with 225 estimated minutes and 25 minutes already recorded
    When I complete 4 more focus blocks on "Report"
    And I stop a focus block on "Report" after 10 minutes
    And I complete 1 more focus block on "Report"
    And I start another focus block on "Report"
    Then the dots for "Report" are "5 completed, 1 partial, 1 completed, 1 running, 1 remaining"
    And the Live Activity dots for "Report" are "5 completed, 1 partial" followed by an ellipsis

  # The timer page redraws every second. An effort popover that had to be redrawn with it cancelled a swipe
  # right after Start. testTimerCollapseRightAfterStart makes that swipe on the iPhone.
  Scenario: The effort popover follows the running timer without the page's clock
    Given a task named "Report" with 75 estimated minutes and 25 minutes already recorded
    When I open the timer from the "Report" row
    And the timer page sets up the effort popover for "Report"
    Then the same effort popover shows 25 minutes and 1 session
    When I start the timer and collapse it after 300 seconds
    Then the same effort popover shows 30 minutes and 1 session

  Scenario: Completing a task removes its reminder and undo restores the same identifier
    Given an open task with an all-day reminder for tomorrow
    When I complete the task with the reminder
    Then the device cancels its pending reminder
    When I restore the task with the reminder
    Then the device schedules the original reminder again

  Scenario: All-day and reminder fields travel in the same task record
    Given the phone has a local task named "Report"
    When the phone sets an all-day due date and day-before reminder
    And the phone and Mac exchange their pending records
    Then the Mac has the all-day due date and day-before reminder on "Report"
