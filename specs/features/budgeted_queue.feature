Feature: Ordered queues with optional daily or weekly budgets and planning suggestions

  Scenario: Daily and weekly cadences roll up into a unified weekly budget summary
    Given an empty planning workspace at reference time
    When I create a weekly queue "读书" with target 180 minutes and first item "精读 DDIA 第 7 章"
    And I create a daily queue "英语精听" with target 30 minutes and first item "The Economist 跟读"
    Then the weekly queue budget summary should have target 390 minutes and spent 0 minutes
    And queue "英语精听" should have weekly equivalent target 210 minutes

  Scenario: Chinese and English queue names share one order by first letter
    Given an empty planning workspace at reference time
    When I create a weekly queue "论文精读" with target 120 minutes and first item "Spanner Paper"
    And I create a weekly queue "读书" with target 180 minutes and first item "DDIA"
    And I create a daily queue "播客精听" with target 25 minutes and first item "Lex Fridman"
    And I create a weekly queue "Reading Notes" with target 60 minutes and first item "Chapter Summary"
    And I create a weekly queue "100 Days Coding" with target 90 minutes and first item "Day 1"
    Then the Queue page should list "播客精听, 读书, 论文精读, Reading Notes, 100 Days Coding"

  Scenario: The Queue page writes the period of a time budget with its progress
    Given an empty planning workspace at reference time
    When I create a daily queue "播客精听" with target 25 minutes and first item "Lex Fridman"
    And I create a weekly queue "读书" with target 180 minutes and first item "DDIA"
    Then the card of queue "播客精听" should read "Today: 0 / 25m"
    And the card of queue "读书" should read "This week: 0m / 3h"

  Scenario: Finishing a Pomodoro on a queue head item deducts budget without auto-completing the item
    Given an empty planning workspace at reference time
    When I create a weekly queue "读书" with target 180 minutes and first item "精读 DDIA 第 7 章"
    And I append item "设计心理学第四章" to queue "读书"
    And I launch focus on queue "读书"
    And 25 minutes of focus elapse
    Then the Pomodoro phase should be breakTime
    And queue "读书" should have cycle spent 25 minutes and remaining 155 minutes
    And queue "读书" head item should still be "精读 DDIA 第 7 章" with 25 spent minutes
    And queue "读书" should not be budget met

  Scenario: Completing a queue head item advances the next item and undo restores exact head position
    Given an empty planning workspace at reference time
    When I create a weekly queue "读书" with target 180 minutes and first item "精读 DDIA 第 7 章"
    And I append item "设计心理学第四章" to queue "读书"
    And I complete the head item of queue "读书"
    Then queue "读书" head item should still be "设计心理学第四章" with 0 spent minutes
    And the pending queue item undo should be for "精读 DDIA 第 7 章"
    When I undo the pending queue item completion
    Then queue "读书" head item should still be "精读 DDIA 第 7 章" with 0 spent minutes
    And the pending queue item undo should be empty

  Scenario: Budget-met queues quietly step back from soft planning candidates and cap at 2
    Given an empty planning workspace at reference time
    When I create a daily queue "播客精听" with target 25 minutes and first item "Lex Fridman #442"
    And I create a daily queue "英语精听" with target 30 minutes and first item "The Economist 跟读"
    And I create a weekly queue "读书" with target 180 minutes and first item "精读 DDIA 第 7 章"
    Then soft planning candidates with 90 free minutes should be "英语精听, 播客精听"
    When I launch focus on queue "播客精听"
    And 25 minutes of focus elapse
    Then queue "播客精听" should be budget met
    And soft planning candidates with 90 free minutes should be "英语精听, 读书"
    And soft planning candidates with 10 free minutes should be empty

  Scenario: Budgeted queues never pollute the 2D Planning radar and persist across reloads
    Given an empty planning workspace at reference time
    When I add an important task "Finalize DynamoDB design" due in 24 hours
    And I create a weekly queue "读书" with target 180 minutes and first item "精读 DDIA 第 7 章"
    And I reload the Pomodoro engine from storage
    Then the active ranked plan should contain 1 task
    And queue "读书" head item should still be "精读 DDIA 第 7 章" with 0 spent minutes

  Scenario: Moving a pending item to the top makes it the first item
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "First book"
    And I append item "Second book" to queue "Reading"
    And I move item "Second book" to the top of queue "Reading"
    And I reload the Pomodoro engine from storage
    Then queue "Reading" head item should still be "Second book" with 0 spent minutes

  Scenario: Saving queue item details persists the title and notes
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "First book"
    And I save item "First book" in queue "Reading" as "First chapter" with notes "Read pages 1 to 12"
    And I reload the Pomodoro engine from storage
    Then queue "Reading" head item should still be "First chapter" with 0 spent minutes
    And item "First chapter" in queue "Reading" should have notes "Read pages 1 to 12"

  Scenario: Deleting a queue item leaves the actively timed item in the queue
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "First book"
    And I append item "Second book" to queue "Reading"
    And I launch focus on queue "Reading"
    And I try to delete item "First book" from queue "Reading"
    And I try to delete item "Second book" from queue "Reading"
    Then queue "Reading" should contain only the open item "First book"

  Scenario: A queue created without a budget tracks focus but is excluded from weekly budget totals
    Given an empty planning workspace at reference time
    When I create an unbudgeted queue "Practice" with first item "Scales"
    And I launch focus on queue "Practice"
    And 25 minutes of focus elapse
    And I reload the Pomodoro engine from storage
    Then queue "Practice" should have no budget and 25 minutes focused this week
    And queue "Practice" head item should still be "Scales" with 25 spent minutes
    And the weekly queue budget summary should have target 0 minutes and spent 0 minutes

  Scenario: Restoring a budget after disabling it keeps the previous duration
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 75 minutes and first item "Chapter one"
    And I disable the budget of queue "Reading"
    And I reload the Pomodoro engine from storage
    Then queue "Reading" should have no budget and 0 minutes focused this week
    When I restore the budget of queue "Reading"
    And I reload the Pomodoro engine from storage
    Then queue "Reading" should have a 75 minute weekly budget

  Scenario: Unbudgeted queues fill only spare suggestion slots when there is free time
    Given an empty planning workspace at reference time
    When I create an unbudgeted queue "Practice" with first item "Scales"
    And I create a daily queue "Listening" with target 25 minutes and first item "Episode one"
    And I create a weekly queue "Reading" with target 75 minutes and first item "Chapter one"
    Then soft planning candidates with 90 free minutes should be "Listening, Reading"
    When I launch focus on queue "Listening"
    And 25 minutes of focus elapse
    Then soft planning candidates with 90 free minutes should be "Reading, Practice"
    And soft planning candidates with 10 free minutes should be empty
    And the active ranked plan should contain 0 task

  Scenario: Changing the name and color of a queue keeps its running timer
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "First book"
    And I launch focus on queue "Reading"
    And 10 minutes of focus elapse
    And I give queue "Reading" the name "Books" and the color "sage"
    Then queue "Books" should have the color "sage"
    And the timer should run on queue "Books" with 10 minutes elapsed
    When I reload the Pomodoro engine from storage
    Then queue "Books" should have the color "sage"

  Scenario: A queue never loses its name
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "First book"
    And I give queue "Reading" the name "  " and the color "slate"
    Then queue "Reading" should have the color "slate"
