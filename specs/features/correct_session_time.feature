Feature: Correct the time of a forgotten timer
  A timer that keeps counting can run for hours after the work ended. The app asks once before it records
  60 minutes or more past the plan, and every recorded session can be corrected in Schedule.

  Scenario: Nothing is asked below 60 minutes of overrun
    Given a 50-minute timer on "Report" that keeps counting
    When it has run for 109 minutes
    Then no question about the recorded time is needed

  Scenario: Only the planned time is recorded and the break starts
    Given a 50-minute timer on "Report" that keeps counting
    When it has run for 225 minutes
    Then the question offers 50 minutes or 225 minutes
    When I record only the planned time and take a break
    Then "Report" has one completed session of 50 minutes
    And the break starts now

  Scenario: All of the time is recorded
    Given a 50-minute timer on "Report" that keeps counting
    When it has run for 225 minutes
    And I record all of the time and stop
    Then "Report" has one completed session of 225 minutes

  Scenario: An end time is chosen
    Given a 50-minute timer on "Report" that keeps counting
    When it has run for 225 minutes
    And I record until 30 minutes after the start and stop
    Then "Report" has one session of 30 minutes that stopped early

  Scenario: Cancel keeps the timer running
    Given a 50-minute timer on "Report" that keeps counting
    When it has run for 225 minutes
    And I cancel the question
    Then the timer still runs with 225 minutes and nothing is recorded

  Scenario: Paused time is not overrun
    Given a 50-minute timer on "Report" that keeps counting
    When it has run for 60 minutes
    And it is paused for 120 minutes and runs for 10 more
    Then no question about the recorded time is needed

  Scenario: A recorded session is set back to its plan
    Given a recorded session of 225 minutes with a plan of 50 minutes
    When I set the session to its planned time
    Then the day shows 50 minutes of focus and one completed dot
    When I undo the change of the session
    Then the day shows 225 minutes of focus and one completed dot

  Scenario: A session cannot reach into the next one
    Given a recorded session of 225 minutes with a plan of 50 minutes
    And the next session starts 10 minutes after it
    Then its end can be set from 1 to 235 minutes after its start

  Scenario: A deleted session is gone after the undo time
    Given a recorded session of 225 minutes with a plan of 50 minutes
    When I delete the session and undo it after 3 seconds
    Then the day shows 225 minutes of focus and one completed dot
    When I delete the session and undo it after 4 seconds
    Then the day shows no recorded session
