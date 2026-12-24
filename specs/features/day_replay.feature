Feature: Replay an ended day
  The replay reads the records that the Schedule page shows and writes nothing.

  Scenario: Only an ended day can be replayed
    Given it is 1 minute before midnight on December 20
    And Schedule shows today
    Then Schedule does not offer a replay
    When Schedule moves back 1 day
    Then Schedule offers a replay of December 19
    When Schedule moves forward 2 days
    Then Schedule does not offer a replay

  Scenario: The chosen day becomes replayable when midnight ends it
    Given it is 1 minute before midnight on December 20
    And Schedule shows today
    When Schedule moves forward 1 day
    And 1 minute passes
    Then Schedule does not offer a replay
    When 1440 minutes pass
    Then Schedule offers a replay of December 21

  Scenario: A page that follows today does not offer a replay after midnight
    Given it is 1 minute before midnight on December 20
    And Schedule shows today
    When 1 minute passes
    Then Schedule does not offer a replay

  Scenario: A focus session across midnight is split but counted once
    Given a focus session from 23:40 on December 19 to 00:30 on December 20
    When I replay December 19
    Then the replay has 20 minutes of focus and 0 focus sessions
    When I replay December 20
    Then the replay has 30 minutes of focus and 1 focus session

  Scenario: A focus session that ends at midnight counts on the day it filled
    Given a focus session from 23:35 on December 19 to 00:00 on December 20
    When I replay December 19
    Then the replay has 25 minutes of focus and 1 focus session
    When I replay December 20
    Then the replay has 0 minutes of focus and 0 focus sessions

  Scenario: Focus covers meetings, and meetings cover sleep
    Given a focus session from 14:30 to 14:55 on December 20
    And a focus session from 01:00 to 01:25 on December 20
    And a meeting from 14:00 to 15:00 on December 20
    And a meeting from 23:30 to 23:50 on December 20
    When I replay December 20
    Then 14:10 shows a meeting
    And 14:40 shows focus
    And 01:10 shows focus
    And 23:40 shows a meeting
    And 03:00 shows sleep
    And 12:00 shows rest
    And the replay has 55 minutes of meetings

  Scenario: A short gap keeps the person at the desk while the timeline shows the record
    Given a focus session from 10:00 to 10:25 on December 20
    And a focus session from 10:39 to 11:04 on December 20
    When I replay December 20
    Then 10:30 shows rest
    And the person is at the desk at 10:30

  Scenario: Daylight saving days keep their real length
    Given the time zone is America/Los_Angeles
    When I replay March 8
    Then the replay lasts 23 hours and plays for 23 seconds
    And 2 hours into the replay the clock reads 3
    When I replay November 1
    Then the replay lasts 25 hours and plays for 25 seconds
    And 2 hours into the replay the clock reads 1

  Scenario: Sleep times apply at once
    Given the usual sleep is from 01:30 to 09:00
    When I replay December 20
    Then 01:00 shows rest
    And 08:30 shows sleep
    Given the usual sleep is from 07:00 to 07:00
    When I replay December 20
    Then 03:00 shows rest

  Scenario: Without calendar access the replay has no meetings
    Given a focus session from 14:30 to 14:55 on December 20
    And a meeting from 14:00 to 15:00 on December 20
    But calendar access is off
    When I replay December 20
    Then 14:10 shows rest
    And 14:40 shows focus
    And the replay has 0 minutes of meetings

  Scenario: An ended day without records still replays
    When I replay December 20
    Then 03:00 shows sleep
    And 12:00 shows rest
    And the replay has 0 minutes of focus and 0 focus sessions

  Scenario: Every move of the playhead moves the end of playback
    When I replay December 20
    And the playhead is at 20:00
    And playback starts
    Then playback ends 4 seconds later
    When 1 second passes and the replay goes back 1 hour
    Then playback ends 4 seconds later
    When 1 second passes and the replay goes forward 2 hours
    Then playback ends 1 second later
    When playback reaches the end
    Then the replay is stopped on the summary
    When I play the day again
    Then playback ends 24 seconds later
