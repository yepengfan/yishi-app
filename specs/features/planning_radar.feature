Feature: Label-free 2D quadrant slack radar and anti-slip Next ranking

  Scenario: The radar waits for the first task
    Given an empty planning workspace at reference time
    Then Tasks shows "No tasks yet" and no radar
    When I add a task titled "Read DDIA Chapter 7" with title only
    Then Tasks shows the radar

  Scenario: The radar leaves with the last open task
    Given an empty planning workspace at reference time
    When I add a task titled "Read DDIA Chapter 7" with title only
    And I complete task "Read DDIA Chapter 7" from the Tasks list
    Then Tasks shows "All done" and no radar
    When I use the task completion undo banner
    Then Tasks shows the radar

  Scenario: Adding a task with title only places it calmly in Q2 using default prior
    Given an empty planning workspace at reference time
    When I add a task titled "Read DDIA Chapter 7" with title only
    Then task "Read DDIA Chapter 7" should be in quadrant Q2
    And task "Read DDIA Chapter 7" should have slack status noDeadline
    And task "Read DDIA Chapter 7" should have estimate source defaultPrior of 50 minutes
    And task "Read DDIA Chapter 7" should be on the calm side of the guard line

  Scenario: Anti-slip urgency pulls a tight high-effort important task into Q1 as Next #1
    Given an empty planning workspace at reference time
    When I add an important task "Finalize DynamoDB table design" due in 18 hours with manual duration 120 minutes
    And I add an important task "Polish Liquid Glass animation" due in 96 hours with manual duration 25 minutes
    Then task "Finalize DynamoDB table design" should be in quadrant Q1
    And task "Finalize DynamoDB table design" should have slack status guardRail
    And task "Polish Liquid Glass animation" should be in quadrant Q2
    And task "Polish Liquid Glass animation" should have slack status calm
    And task "Finalize DynamoDB table design" should be ranked Next #1

  Scenario: Manual duration override takes precedence over statistical baseline and recalculates quadrant
    Given an empty planning workspace at reference time
    And 3 completed historical tasks with recorded durations 25, 30, and 35 minutes
    When I add an important task "Write offline eval harness" due in 24 hours
    Then task "Write offline eval harness" should have estimate source historicalBaseline
    And task "Write offline eval harness" should be in quadrant Q2
    When I set manual duration override of 180 minutes on "Write offline eval harness"
    Then task "Write offline eval harness" should have estimate source userOverride of 180 minutes
    And task "Write offline eval harness" should be in quadrant Q1
    And task "Write offline eval harness" should be on the urgent side of the guard line

  Scenario: Vertical importance drag updates quadrant and re-ranks Next while locking radar X
    Given an empty planning workspace at reference time
    When I add an important task "Review CDK IAM policy" due in 120 hours with manual duration 50 minutes
    And I add a normal task "Archive downloads folder" with no deadline
    Then task "Archive downloads folder" should be in quadrant Q4
    And I record the radar X position of "Archive downloads folder"
    When I drag the importance of "Archive downloads folder" to 0.92
    Then task "Archive downloads folder" should be in quadrant Q2
    And the radar X position of "Archive downloads folder" should remain unchanged
    And task "Archive downloads folder" should be ranked Next #1

  Scenario: Selecting a radar dot and clearing selection manages bidirectional list linkage
    Given an empty planning workspace at reference time
    When I add an important task "Ship planning radar" due in 16 hours with manual duration 100 minutes
    And I add a normal task "Renew domain SSL" with no deadline
    Then no planning task should be inspected
    When I select radar dot for "Renew domain SSL"
    Then the inspected planning task should be "Renew domain SSL"
    When I tap empty space on the radar
    Then no planning task should be inspected
    And task "Ship planning radar" should be ranked Next #1
    When I select radar dot for "Renew domain SSL"
    And I select radar dot for "Ship planning radar"
    Then the inspected planning task should be "Ship planning radar"
    When I select radar dot for "Ship planning radar"
    Then no planning task should be inspected

  Scenario: Completing a task removes it from active radar while preserving ground truth for baseline_v0
    Given an empty planning workspace at reference time
    And 2 completed historical tasks with recorded durations 40 and 50 minutes
    And focus is set to keep counting
    When I add an important task "Benchmark SnapStart latency" due in 48 hours
    And I launch focus on "Benchmark SnapStart latency"
    And 60 minutes of focus elapse
    And I log and complete the active focus task
    Then task "Benchmark SnapStart latency" should not appear in the active ranked plan
    When I add an important task "Draft Phase 4 replay dataset" with no deadline
    Then task "Draft Phase 4 replay dataset" should have estimate source historicalBaseline
    And task "Draft Phase 4 replay dataset" should have baseline sample count 3

  Scenario: Launching focus from a planned task binds the active Pomodoro session to that task
    Given an empty planning workspace at reference time
    When I add an important task "Audit Live Activity transitions" due in 24 hours with manual duration 50 minutes
    And I launch focus on "Audit Live Activity transitions"
    Then the Pomodoro phase should be focusing
    And the active focus session should be bound to "Audit Live Activity transitions"

  Scenario: Restoring a completed task returns it to active radar while keeping logged focus time and newest-first history
    Given an empty planning workspace at reference time
    When I add an important task "First finished work" due in 36 hours with manual duration 50 minutes
    And I add an important task "Second finished work" due in 18 hours with manual duration 120 minutes
    And I launch focus on "First finished work"
    And 20 minutes of focus elapse
    And I complete the focused task directly from Focus
    And I launch focus on "Second finished work"
    And 15 minutes of focus elapse
    And I complete the focused task directly from Focus
    Then completed tasks sorted by recency should be "Second finished work" then "First finished work"
    And the pending undo completion task should be "Second finished work"
    When I restore completed task "Second finished work"
    Then task "Second finished work" should remain in the active ranked plan
    And task "Second finished work" should have 15 recorded actual minutes
    And the pending undo completion should be empty
    And completed tasks sorted by recency should be "First finished work" only

  Scenario: The open radar counts the tasks on each side in words
    Given an empty planning workspace at reference time
    When I add a normal task "Read one chapter" with no deadline
    Then the open radar counts "Urgent 0, On track 1" in English and "紧急 0，从容 1" in Chinese
    And VoiceOver reads the radar dot of "Read one chapter" as "Normal, On track" in English and "普通，从容" in Chinese
    When I add an important task "Finalize the design" due in 3 hours with manual duration 120 minutes
    Then the open radar counts "Urgent 1, On track 1" in English and "紧急 1，从容 1" in Chinese
    And VoiceOver reads the radar dot of "Finalize the design" as "Important, Urgent" in English and "重要，紧急" in Chinese

  Scenario: A task row shows its time until the task was started, and then its dots
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours with manual duration 50 minutes
    Then the row of "Finalize the design" shows its time
    When I launch focus on "Finalize the design"
    Then the row of "Finalize the design" shows its dots
    When I stop the active focus session
    Then the row of "Finalize the design" shows its time
    When I launch focus on "Finalize the design"
    And 10 minutes of focus elapse
    And I stop the active focus session
    Then the row of "Finalize the design" shows its dots

  Scenario: The first task is a card and all others share one list
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours with manual duration 120 minutes
    Then the task list has one card with 1 row
    When I add a normal task "Read one chapter" with no deadline
    And I add a normal task "Renew the domain" with no deadline
    And I add an important task "Plan the trip" with no deadline
    Then the task list has a card with 1 row and a card with 3 rows

  Scenario: The one-line radar uses the time axis of the full radar
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours with manual duration 120 minutes
    And I add a normal task "Read one chapter" with no deadline
    Then the one-line radar shows 2 separate dots
    And each dot on the one-line radar lies at the position of its task on the time axis
    And the one-line radar says "Radar: Urgent: 1, On track: 1" in English and "雷达：紧急 1 项，从容 1 项" in Chinese

  Scenario: Dots that would lie on top of each other become one dot with a number
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours with manual duration 120 minutes
    And I add a normal task "Read one chapter" with no deadline
    And I add a normal task "Renew the domain" with no deadline
    And I add an important task "Plan the trip" with no deadline
    Then the one-line radar shows a dot for 1 task and a dot for 3 tasks

  Scenario: The one-line radar opens into the full radar as one picture
    Given an empty planning workspace at reference time
    When I add an important task "Finalize the design" due in 3 hours with manual duration 120 minutes
    And I add a normal task "Read one chapter" with no deadline
    And I add a normal task "Renew the domain" with no deadline
    And I add an important task "Plan the trip" with no deadline
    Then each radar dot starts at its place on the line and ends at its place on the open radar
    And the number on the line lies between the dots it opens into while the radar opens
    And the radar tiles stay below the words while they are as wide as the card

  Scenario: A radar that is let go settles by its position and speed
    Then a radar let go at 40 percent closes
    And a radar let go at 60 percent opens
    And a radar let go at 10 percent while it moves down quickly opens
    And a radar let go at 90 percent while it moves up quickly closes
    And a radar pulled past its ends moves less than the finger
