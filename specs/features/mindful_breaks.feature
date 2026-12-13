Feature: Record iPhone breaks as Apple Health Mindful Minutes
  Scenario: An automatic break ends while the iPhone app is suspended
    Given a timer on an iPhone opted in to Apple Health
    And a one-minute focus and five-minute break are started
    When the timer next runs after the break deadline
    Then one mindful session of 300 seconds is pending

  Scenario: An early break ending uses the actual length
    Given a timer on an iPhone opted in to Apple Health
    And a one-minute focus and five-minute break are started
    When I skip the break after 91 seconds
    Then one mindful session of 91 seconds is pending

  Scenario: A break shorter than a minute is skipped
    Given a timer on an iPhone opted in to Apple Health
    And a one-minute focus and five-minute break are started
    When I skip the break after 59 seconds
    Then no mindful session is pending

  Scenario: A break completed on a Mac does not go to Apple Health
    Given a timer on a Mac
    And a one-minute focus and five-minute break are started
    When the timer next runs after the break deadline
    Then no mindful session is pending

  Scenario: A recently finished break can show a Health confirmation banner
    Given a timer on an iPhone opted in to Apple Health
    And a one-minute focus and five-minute break are started
    When the app confirms the recording 30 seconds after the break ends
    Then the confirmation can show a banner

  Scenario: A late Health confirmation appears only in Notification Center
    Given a timer on an iPhone opted in to Apple Health
    And a one-minute focus and five-minute break are started
    When the app confirms the recording 120 seconds after the break ends
    Then the confirmation is list only
