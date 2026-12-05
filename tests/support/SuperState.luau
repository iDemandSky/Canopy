-- The package as the Studio suites require it: the processed copy in the test place, through an instance require, because Lest's bundler does not resolve the relative requires of `src/init.luau`.
const ReplicatedStorage = game:GetService("ReplicatedStorage")

return require(ReplicatedStorage:WaitForChild("SuperState")) :: any
