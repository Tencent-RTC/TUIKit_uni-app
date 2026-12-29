//
//  TUIEffectPlayerService.h
//  TCEffectPlayerKit
//
//  Created by krabyu on 2024/7/18.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Explicit registration for statically linked hosts, including SwiftPM.
FOUNDATION_EXPORT void TCEffectPlayerKitRegisterServices(void);

@interface TUIEffectPlayerService : NSObject

@end

NS_ASSUME_NONNULL_END
