-- Event patterns and trusted custom actions. See operations.md "Mission emotes".
local Actions = require('automacros.emote_actions')
return {
    {
        id = 'avatar_knee',
        prompt = 'The ice encrusted Avatar of War shouts that #1# must bend the knee!',
        success = 'The Avatar of War nods, accepting the subservience of those that gave it#*#',
        failure = 'The restless Avatar of War punishes #1#.',
        cancel = 'The Avatar of War changes the rules and chooses a new field of battle!',
        action = Actions.duck,
    },
}
