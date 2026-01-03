"""
User service for managing users.
Supports multiple login providers: anonymous, huawei, apple, wechat, alipay, phone.
"""
from datetime import datetime
from typing import Optional
from sqlalchemy.orm import Session
from app.models.user import User


class UserService:
    """Service for user management operations."""
    
    def __init__(self, db: Session):
        self.db = db
    
    def get_or_create_user(
        self,
        provider_user_id: str,
        provider: str = "anonymous",
        ip_address: Optional[str] = None,
        device_platform: Optional[str] = None,
        app_version: Optional[str] = None
    ) -> User:
        """
        Get existing user by provider + provider_user_id or create a new one.
        Also updates last_seen_at and other metadata.
        
        Args:
            provider_user_id: Unique ID from provider (open_id, device_uuid, phone, etc.)
            provider: Login provider ('anonymous', 'huawei', 'apple', 'wechat', 'alipay', 'phone')
            ip_address: Client IP address
            device_platform: Platform identifier ('ios', 'harmony')
            app_version: App version string
        
        Returns:
            User instance
        """
        user = self.db.query(User).filter(
            User.provider == provider,
            User.provider_user_id == provider_user_id
        ).first()
        
        now = datetime.utcnow()
        
        if user is None:
            # Create new user
            user = User(
                provider=provider,
                provider_user_id=provider_user_id,
                created_at=now,
                updated_at=now,
                last_ip=ip_address,
                last_seen_at=now,
                device_platform=device_platform,
                app_version=app_version,
                is_pro=False
            )
            self.db.add(user)
            self.db.commit()
            self.db.refresh(user)
        else:
            # Update existing user's metadata
            user.last_seen_at = now
            user.updated_at = now
            if ip_address:
                user.last_ip = ip_address
            if device_platform:
                user.device_platform = device_platform
            if app_version:
                user.app_version = app_version
            self.db.commit()
            self.db.refresh(user)
        
        return user
    
    def get_user_by_provider(self, provider: str, provider_user_id: str) -> Optional[User]:
        """Get user by provider + provider_user_id without creating."""
        return self.db.query(User).filter(
            User.provider == provider,
            User.provider_user_id == provider_user_id
        ).first()
    
    def is_pro_user(self, user: User) -> bool:
        """
        Check if user has active pro subscription.
        
        Returns:
            True if user is pro and subscription is valid
        """
        if not user.is_pro:
            return False
        
        # Lifetime users never expire
        if user.pro_type == "lifetime":
            return True
        
        # Check expiration for subscription users
        if user.pro_expire_at and user.pro_expire_at > datetime.utcnow():
            return True
        
        return False
