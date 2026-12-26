Feature: Settings on one page

  # YishiSettingsPageUITests checks the controls and pictures on the page itself.
  Scenario: The round picture follows the focus and break lengths
    Given an empty planning workspace at reference time
    Then focus takes 25 of 30 minutes in the round picture
    And the round picture ends with a break
    When the focus settings are 60 minutes of focus and 1 minutes of break
    Then focus takes 60 of 61 minutes in the round picture
    When the focus settings are 1 minutes of focus and 30 minutes of break
    Then focus takes 1 of 31 minutes in the round picture

  Scenario: Keep Counting shows open-ended overtime in place of the break
    Given an empty planning workspace at reference time
    When focus is set to keep counting
    Then the round picture ends with open-ended overtime

  Scenario: The day picture runs from noon to noon so a night stays in one piece
    Given the usual sleep is from 22:00 to 05:00
    Then sleep fills the day picture from 10 to 17 hours after noon
    When the usual sleep is from 01:00 to 09:00
    Then sleep fills the day picture from 13 to 21 hours after noon

  Scenario: Equal bedtime and wake time leave sleep out
    Given the usual sleep is from 23:00 to 23:00
    Then the day picture has no sleep

  Scenario: The page uses short names in both languages
    Then "Start Break" and "Keep Counting" read "自动休息" and "继续计时" in Simplified Chinese
    And "Bedtime" and "Wake Up" read "睡觉" and "起床" in Simplified Chinese
    And "Used in Replay Day." and "Replay Day leaves sleep out." read "用于「回放这一天」。" and "「回放这一天」不画睡眠。" in Simplified Chinese
