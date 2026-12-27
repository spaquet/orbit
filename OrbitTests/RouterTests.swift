import Foundation
import SwiftUI
import Testing
@testable import Orbit

@MainActor
struct RouterTests {
    @Test func selectionAndCompactColumnStayTogether() {
        let router = Router()
        let id = ProfileID.random()
        router.person = id
        #expect(router.peopleColumn == .detail)
        // Going back on a narrow screen clears the selection.
        router.peopleColumn = .sidebar
        #expect(router.person == nil)
        router.person = id
        router.person = nil
        #expect(router.peopleColumn == .sidebar)
    }

    @Test func goingBackFromAPageStaysInTheChat() {
        let router = Router()
        let id = GroupID.random()
        router.open(.group(id))
        router.chatPath = [.groupAccess(id), .members(id)]
        // SwiftUI reports the list first and closes the page afterwards.
        router.chatColumn = .sidebar
        router.chatPath.removeLast()
        #expect(router.chat == .group(id) && router.chatColumn == .detail && router.chatPath == [.groupAccess(id)])
        router.chatColumn = .sidebar
        router.chatPath.removeLast()
        #expect(router.chat == .group(id) && router.chatColumn == .detail)
        router.chatColumn = .sidebar
        #expect(router.chat == nil && router.chatColumn == .sidebar)
    }

    @Test func openingAnotherChatLeavesItsDetails() {
        let router = Router()
        let id = ProfileID.random()
        router.open(.person(id))
        #expect(router.tab == .chats && router.chatColumn == .detail)
        router.chatPath = [.profile(id)]
        router.open(.group(.random()))
        #expect(router.chatPath.isEmpty)
        router.hasRoomBesideChat = true
        router.toggleGroupAccess(.random())
        #expect(router.showsGroupAccess)
        router.chatColumn = .sidebar
        #expect(router.chat == nil && !router.showsGroupAccess)
        router.open(.person(id))
        router.close(id)
        #expect(router.chat == nil && router.chatColumn == .sidebar)
    }

    @Test func groupAccessKeepsItsPagesWhenFolding() {
        let router = Router()
        let id = GroupID.random()
        router.open(.group(id))
        router.toggleGroupAccess(id)
        router.chatPath.append(.members(id))
        #expect(router.chatPath == [.groupAccess(id), .members(id)] && !router.showsGroupAccess)
        router.hasRoomBesideChat = true
        #expect(router.chatPath.isEmpty && router.showsGroupAccess && router.accessPath == [.members(id)])
        router.hasRoomBesideChat = false
        #expect(router.chatPath == [.groupAccess(id), .members(id)] && !router.showsGroupAccess)
        let stack = router.chatStack
        router.closeGroupAccess()
        // Without a new stack, SwiftUI keeps showing the closed page.
        #expect(router.chatPath.isEmpty && router.chat == .group(id) && router.chatStack != stack)
    }

    @Test func aGroupOpenedFromActivityReturnsThere() {
        let router = Router()
        let id = GroupID.random()
        router.tab = .activity
        router.activity = .group(id)
        router.activityPath = [.members(id)]
        router.activityColumn = .sidebar
        router.activityPath.removeLast()
        #expect(router.activity == .group(id) && router.activityColumn == .detail)
        router.activityColumn = .sidebar
        #expect(router.activity == nil && router.tab == .activity && router.chat == nil)
        // Leaving the group from there closes it too.
        router.activity = .group(id)
        router.closeGroup(id)
        #expect(router.activity == nil && router.activityColumn == .sidebar)
    }

    @Test func sheetsCoverTheConversation() {
        let router = Router()
        #expect(!router.isCovered)
        router.sheet = .newConversation
        #expect(router.isCovered)
        router.sheet = nil
        let cover = UUID()
        router.covers.insert(cover)
        #expect(router.isCovered)
        router.covers.remove(cover)
        #expect(!router.isCovered)
    }

    @Test func switchingProfilesForgetsDrafts() {
        let router = Router()
        router.tab = .profile
        router.sheet = .editProfile
        router.drafts[UUID()] = "Hello"
        router.open(.person(.random()))
        router.tab = .profile
        router.reset()
        #expect(router.drafts.isEmpty && router.chat == nil && router.sheet == nil && router.tab == .profile)
    }
}
