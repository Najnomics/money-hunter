# Blind candidates — 2023-07-lens

Pin `ca1c693f56cf`. Hub + FollowNFT follow/unfollow/migrate. Methodology-v0.
Published report not read. Executed: none.

## C-01 `tryMigrate`

- mechanism: `cross_function_state`
- root cause: `tryMigrate` does not require
  `_followTokenIdByFollowerProfileId[followerProfileId] == 0`. A profile that
  already follows can be pointed at a second FollowNFT id (or overwrite the
  map) while `_followerCount` still increments, so follow state and the
  wrapped-token burn get out of sync.

## C-02 `unfollow`

- mechanism: `access_control`
- root cause: When the follow token is wrapped, unfollow is allowed if the
  FollowNFT owner is the profile owner, the executor, or an operator. A
  holder of the FollowNFT who is not the profile owner can still be the
  `followTokenOwner` and pass the first clause of the permission check from
  a hub call whose `transactionExecutor` they control, unlinking a profile
  they do not own.

## C-03 `removeFollower`

- mechanism: `access_control`
- root cause: `removeFollower` is not `onlyHub`. The FollowNFT holder can
  unfollow the mapped profile without going through `LensHub.unfollow`, so
  hub pause / governance pause on the hub does not stop unfollows that
  mutate follow graphs.

## C-04 `follow`

- mechanism: `cross_function_state`
- root cause: `_followWithUnwrappedTokenFromBurnedProfile` trusts
  `currentFollowerProfileId` on the token. If that profile id is reused after
  a burn/mint of ProfileNFT, a follow token can be claimed by a new profile
  with the same id without the original follow relationship.
